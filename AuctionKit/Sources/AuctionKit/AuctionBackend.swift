import Foundation
import os

/// The pretend server's side of the buyer's bids: it owns the ledger, judges each request when it
/// arrives, and writes the ledger to disk. The simulated service talks to it, and the app's store
/// only reads the snapshots it hands back.
///
/// Being an actor keeps each check and save one step (nothing runs between them) and keeps disk
/// writes off the main actor. A write always comes before the change it records: if the disk says
/// no, nothing changes.
public actor AuctionBackend: LedgerAccess {
    /// What the store mirrors after a change.
    public struct Snapshot: Sendable, Equatable {
        /// The bids, the anchor and the rival setting they were made under.
        public let ledger: BuyerLedger
        /// Goes up on a reset and a re-anchor. A request sent before that is refused on arrival.
        public let epoch: Int
        /// Goes up on every change, so the store can ignore a snapshot older than the one it has.
        public let revision: Int
    }

    /// The result of handing the backend a new inventory.
    public struct Installed: Sendable {
        public let snapshot: Snapshot
        /// True when no lot was live, so the auctions were restarted from now.
        public let reanchored: Bool
        /// True when that restart cleared bids.
        public let clearedBids: Bool
    }

    private var ledger: BuyerLedger
    private var epoch = 0
    private var revision = 0
    /// The epoch each lot's request was sent in, until it arrives.
    private var sentIn: [String: Int] = [:]
    private var schedule = AuctionSchedule(vehicles: [])
    private var vehicles: [String: Vehicle] = [:]
    private var windows: [String: AuctionWindow] = [:]
    /// The launch's ledger isn't on disk yet (first launch, or a damaged file was moved aside).
    private var needsSave: Bool
    /// False when the saved file couldn't be read and couldn't be moved aside: it is then left alone.
    private let savingEnabled: Bool
    private var checkedAnchor = false
    private let clock: any AuctionClock
    private let write: @Sendable (BuyerLedger) throws -> Void
    private let log = Logger(subsystem: "com.alireza12t.theblock", category: "AuctionBackend")

    /// - Parameters:
    ///   - ledger: what was read from disk at launch, with its rival setting.
    ///   - needsSave: the file doesn't hold `ledger` yet. `saveLaunchLedger()` writes it.
    ///   - savingEnabled: false to never write (the file on disk must not be replaced).
    ///   - write: writes a ledger to disk, throwing if it couldn't.
    public init(
        ledger: BuyerLedger,
        needsSave: Bool,
        savingEnabled: Bool,
        clock: any AuctionClock,
        write: @escaping @Sendable (BuyerLedger) throws -> Void
    ) {
        self.ledger = ledger
        self.needsSave = needsSave
        self.savingEnabled = savingEnabled
        self.clock = clock
        self.write = write
    }

    public var snapshot: Snapshot {
        Snapshot(ledger: ledger, epoch: epoch, revision: revision)
    }

    /// Writes the launch's ledger if the file doesn't hold it yet (first launch, or a damaged file
    /// was moved aside). Called before the first load, so it happens even if that load fails.
    public func saveLaunchLedger() {
        guard needsSave else { return }
        needsSave = false
        do {
            try save(ledger)
        } catch {
            log.error("Couldn't save the ledger: \(error.localizedDescription)")
        }
    }

    /// Takes the lots to judge requests against. The first time, it also restarts the auctions
    /// from now if no lot is live any more (clearing bids, keeping the rival setting).
    public func install(_ vehicles: [Vehicle], schedule: AuctionSchedule) -> Installed {
        var reanchored = false
        var clearedBids = false
        if !checkedAnchor {
            checkedAnchor = true
            if let newAnchor = schedule.newAnchor(replacing: ledger.anchor, now: clock.now) {
                reanchored = true
                clearedBids = !ledger.actions.isEmpty
                // Applied even if the save fails: with nothing live the demo can't go on. The next
                // launch would re-anchor again anyway.
                ledger = BuyerLedger(anchor: newAnchor, rivalEnabled: ledger.rivalEnabled)
                epoch += 1
                revision += 1
                needsSave = true
            }
        }
        saveLaunchLedger()
        self.schedule = schedule
        self.vehicles = Dictionary(vehicles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        windows = schedule.windows(anchor: ledger.anchor)
        return Installed(snapshot: snapshot, reanchored: reanchored, clearedBids: clearedBids)
    }

    /// Call just before sending a request for this lot, with the epoch the sender last saw. If a
    /// reset happens before it arrives, it is refused. A request that arrives without this is refused too.
    public func willSend(vehicleID: String, epoch: Int) {
        sentIn[vehicleID] = epoch
    }

    /// A request has arrived. It is judged at the later of its arrival and the clock's time, so a
    /// saved action is never older than what screens reading the same clock already show.
    public func receive(_ request: BidRequest, vehicleID: String, at arrival: Date) -> Result<BidReceipt, AuctionServiceError> {
        // No record means nobody said it was sent, so its epoch can't be checked: treat it as lost.
        guard let sent = sentIn.removeValue(forKey: vehicleID) else { return .failure(.serverUnavailable) }
        guard sent == epoch else { return .failure(.auctionsRestarted) }
        guard let vehicle = vehicles[vehicleID], let window = windows[vehicleID] else {
            return .failure(.unknownVehicle)
        }
        var updated = ledger
        let result = AuctionDesk.receive(
            request, vehicle: vehicle, window: window, ledger: &updated,
            rival: RivalBidder(isEnabled: ledger.rivalEnabled), now: max(arrival, clock.now)
        )
        guard case .success = result else { return result }
        do {
            try save(updated)
        } catch {
            log.error("Couldn't save the ledger: \(error.localizedDescription)")
            return .failure(.couldNotSave)
        }
        ledger = updated
        revision += 1
        return result
    }

    /// Starts over from now with an empty ledger and the given rival setting. Rival replies are
    /// replayed, not saved, so this is the only way to change that setting. Throws
    /// `AuctionServiceError.couldNotSave`, with nothing changed, if the empty ledger couldn't be saved.
    public func reset(rivalEnabled: Bool) throws -> Snapshot {
        let fresh = BuyerLedger(anchor: clock.now, rivalEnabled: rivalEnabled)
        do {
            try save(fresh)
        } catch {
            log.error("Couldn't save the reset ledger: \(error.localizedDescription)")
            throw AuctionServiceError.couldNotSave
        }
        ledger = fresh
        epoch += 1
        revision += 1
        needsSave = false
        windows = schedule.windows(anchor: fresh.anchor)
        return snapshot
    }

    private func save(_ ledger: BuyerLedger) throws {
        guard savingEnabled else { return }
        try write(ledger)
    }
}
