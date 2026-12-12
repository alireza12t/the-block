import AuctionKit
import Foundation
import Observation
import os

/// What happened to a bid or Buy now, for the sheet that sent it.
enum BidOutcome: Sendable, Equatable {
    /// Accepted and saved. The receipt has the lot as it is right after.
    case placed(BidReceipt)
    /// Nothing was placed. `error.isNetworkFailure` means the request never got an answer (offer
    /// Try again); otherwise the rules said no, and `error.message(for:)` says why in plain words.
    case failed(AuctionServiceError)
}

/// The one source of truth for the screens.
///
/// Reading: `vehicles`, `state(for:)` (changes only when a lot really changes, so it doesn't redraw
/// every second), `now` (changes every second: only countdown labels should read it), `loadState`,
/// `isOnline`, `inFlight`, `notice`.
///
/// Acting: `placeBid`, `buyNow`, `resetDemo`, `refresh`, `retry`.
///
/// Events: each time a lot changes in a way worth telling the buyer about, an `AuctionEvent` is
/// added to `events`. The UI reacts to `events` changing, handles what `drainEvents()` returns, and
/// ignores an empty result. Events are never raised for the first look at the lots (launch, reset).
@MainActor @Observable
final class AuctionStore {
    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(AuctionServiceError)
    }

    /// Everything a service needs from the store. Tests can build their own service from it.
    struct ServiceDependencies: Sendable {
        let ledger: any LedgerAccess
        let clock: any AuctionClock
        let profile: @Sendable () async -> NetworkProfile
        let isOnline: @Sendable () async -> Bool
    }

    // MARK: State the screens read

    /// Vehicles with a readable start time, in file order. Empty until the first load finishes.
    private(set) var vehicles: [Vehicle] = []
    /// Vehicles left out of the schedule (bad start time or repeated id).
    private(set) var unscheduled: [MalformedAuctionStart] = []
    private(set) var loadState: LoadState = .loading
    private(set) var isRefreshing = false
    /// Why the last refresh failed, or nil. The list on screen stays as it was.
    private(set) var refreshError: AuctionServiceError?
    private(set) var windows: [String: AuctionWindow] = [:]
    private(set) var ledger: BuyerLedger
    /// Updated once a second. Only small countdown views should read it.
    private(set) var now: Date {
        didSet { updateNowMinute() }
    }
    /// `now` cut down to the minute. Changes once a minute, so screen reader labels can read it
    /// without being rebuilt every second.
    private(set) var nowMinute: Date
    private(set) var isOnline: Bool
    /// Lots with a request on its way. One at a time per lot.
    private(set) var inFlight: [String: BidRequest] = [:]
    /// A one-time message for the buyer (for example "Auctions restarted..."). Clear it with `dismissNotice()`.
    private(set) var notice: String?
    private(set) var events: [AuctionEvent] = []

    var networkProfile: NetworkProfile
    /// Whether simulated dealers answer the buyer's bids. Changes only through `resetDemo(rivalEnabled:)`.
    private(set) var rivalEnabled: Bool

    // MARK: Plumbing

    @ObservationIgnored private let clock: any AuctionClock
    @ObservationIgnored private let ledgerStore: LedgerStore
    @ObservationIgnored private let network: any NetworkStatus
    @ObservationIgnored private let inventory: @Sendable () async throws -> [Vehicle]
    @ObservationIgnored private var service: (any AuctionService)!
    @ObservationIgnored private var schedule = AuctionSchedule(vehicles: [])
    @ObservationIgnored private var vehiclesByID: [String: Vehicle] = [:]
    /// One small observable box per lot, so a change to one lot only redraws views that read that lot.
    @ObservationIgnored private var lotBoxes: [String: LotBox] = [:]
    /// Bumped by `resetDemo()` and by a re-anchor. A request sent before the bump is refused on arrival.
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var inFlightEpochs: [String: Int] = [:]
    /// False when the saved file couldn't be read and couldn't be moved aside: we then leave it alone.
    @ObservationIgnored private var savingEnabled = true
    @ObservationIgnored private let writeLedger: @Sendable (BuyerLedger) throws -> Void
    @ObservationIgnored private var checkedAnchorAtLaunch = false
    /// The once-a-second loop. Visible so tests can wait for it to finish after `stop()`.
    @ObservationIgnored private(set) var tickTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// The refresh started when the connection came back, so tests can wait for it.
    @ObservationIgnored private(set) var reconnectRefresh: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "com.alireza12t.theblock", category: "AuctionStore")

    /// - Parameters:
    ///   - inventory: where the vehicles come from. Also the offline fallback (see `load()`).
    ///   - ledgerWriter: how an accepted action is written to disk. Tests inject one that fails.
    ///   - serviceFactory: builds the service. The default is a `SimulatedAuctionService` using `networkProfile`.
    init(
        clock: any AuctionClock,
        ledgerStore: LedgerStore,
        network: any NetworkStatus,
        networkProfile: NetworkProfile = .realistic,
        rivalEnabled: Bool = true,
        resetLedger: Bool = false,
        inventory: @escaping @Sendable () async throws -> [Vehicle] = { try VehicleLoader.loadBundled() },
        ledgerWriter: (@Sendable (BuyerLedger) throws -> Void)? = nil,
        serviceFactory: ((ServiceDependencies) -> any AuctionService)? = nil
    ) {
        self.clock = clock
        self.ledgerStore = ledgerStore
        self.network = network
        self.inventory = inventory
        writeLedger = ledgerWriter ?? { try ledgerStore.save($0) }
        self.networkProfile = networkProfile
        self.rivalEnabled = rivalEnabled
        isOnline = network.isOnline

        let launchTime = clock.now
        now = launchTime
        nowMinute = Self.minute(of: launchTime)
        var startupNotice: String?
        var needsSave = false
        let loaded: LedgerStore.Loaded = resetLedger ? .missing : ledgerStore.load(now: launchTime)
        switch loaded {
        case .ledger(let saved):
            ledger = saved
        case .missing:
            ledger = BuyerLedger(anchor: launchTime)
            needsSave = true
        case .damaged(let movedTo):
            ledger = BuyerLedger(anchor: launchTime)
            if movedTo != nil {
                startupNotice = "Your saved bids couldn't be read, so they were cleared."
                needsSave = true
            } else {
                // The damaged file is still in place. Don't write over it.
                savingEnabled = false
                startupNotice = "Your saved bids couldn't be read. Bids from this session won't be saved."
            }
        case .unreadable:
            ledger = BuyerLedger(anchor: launchTime)
            savingEnabled = false
            startupNotice = "Your saved bids couldn't be opened. Bids from this session won't be saved."
        }
        notice = startupNotice
        if needsSave { save() }

        let dependencies = ServiceDependencies(
            ledger: ClosureLedgerAccess { [weak self] request, vehicleID, at in
                await self?.receive(request, vehicleID: vehicleID, at: at) ?? .failure(.serverUnavailable)
            },
            clock: clock,
            profile: { [weak self] in await self?.networkProfile ?? .realistic },
            isOnline: { [weak self] in await self?.isOnline ?? false }
        )
        service = serviceFactory?(dependencies) ?? SimulatedAuctionService(
            inventory: inventory,
            ledger: dependencies.ledger,
            clock: clock,
            profile: dependencies.profile,
            isOnline: dependencies.isOnline
        )

        network.onChange = { [weak self] online in self?.connectionChanged(online: online) }
    }

    // MARK: Lifecycle

    /// Starts the network monitor, the first load and the once-a-second tick. Safe to call twice.
    func start() {
        network.start()
        if loadTask == nil {
            loadTask = Task { [weak self] in await self?.load() }
        }
        guard tickTask == nil else { return }
        tickTask = Task { [weak self, clock] in
            while !Task.isCancelled {
                try? await clock.sleep(for: 1)
                guard !Task.isCancelled, let self else { return }
                self.tick()
            }
        }
    }

    func stop() {
        tickTask?.cancel()
        loadTask?.cancel()
        tickTask = nil
        loadTask = nil
        network.stop()
    }

    // MARK: Reading

    /// The lot as of the last tick (and as of any accepted request). Reading it only watches this one
    /// lot, so a change to another lot doesn't redraw the caller.
    func state(for vehicle: Vehicle) -> LotState {
        lotBoxes[vehicle.id]?.state ?? derive(vehicle, at: now)
    }

    func state(forVehicleID id: String) -> LotState? {
        guard let box = lotBoxes[id] else {
            _ = vehicles // not loaded yet: be told when the list arrives
            return nil
        }
        return box.state
    }

    func vehicle(withID id: String) -> Vehicle? {
        _ = vehicles
        return vehiclesByID[id]
    }

    /// Takes every pending event. Call it from one root consumer only (for example the app shell):
    /// a second caller would take events the first one never sees.
    func drainEvents() -> [AuctionEvent] {
        let drained = events
        if !drained.isEmpty { events = [] }
        return drained
    }

    func dismissNotice() {
        notice = nil
    }

    // MARK: Loading

    /// Loads the inventory through the service. The first load shows `.loading`, then `.loaded` or
    /// `.failed`. If the device is offline on the first load, the bundled vehicles are used so the
    /// buyer still sees the lots (the offline banner explains the rest).
    func load() async {
        loadState = .loading
        do {
            apply(try await service.loadInventory())
            loadState = .loaded
        } catch let error as AuctionServiceError where error == .offline {
            if let bundled = try? await inventory() {
                apply(bundled)
                loadState = .loaded
            } else {
                loadState = .failed(error)
            }
        } catch let error as AuctionServiceError {
            loadState = .failed(error)
        } catch {
            loadState = .failed(.serverUnavailable)
        }
    }

    /// Try again after a failed first load.
    func retry() async {
        await load()
    }

    /// Reloads the inventory (pull to refresh, or the connection came back). A failure keeps the
    /// current list and sets `refreshError`. If the first load never worked, this is `retry()`.
    func refresh() async {
        if vehicles.isEmpty, case .failed = loadState {
            await load()
            return
        }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            apply(try await service.loadInventory())
            refreshError = nil
        } catch let error as AuctionServiceError {
            refreshError = error
        } catch {
            refreshError = .serverUnavailable
        }
    }

    // MARK: Bidding

    /// Sends a bid. Runs to the end even if the caller is cancelled (a request that was sent can't
    /// be taken back). Never throws: the outcome says what happened.
    func placeBid(vehicleID: String, amount: Int) async -> BidOutcome {
        await submit(.bid(amount: amount), vehicleID: vehicleID)
    }

    func buyNow(vehicleID: String) async -> BidOutcome {
        await submit(.buyNow, vehicleID: vehicleID)
    }

    private func submit(_ request: BidRequest, vehicleID: String) async -> BidOutcome {
        guard inFlight[vehicleID] == nil else { return .failed(.requestInProgress) }
        inFlight[vehicleID] = request
        inFlightEpochs[vehicleID] = epoch
        defer {
            inFlight[vehicleID] = nil
            inFlightEpochs[vehicleID] = nil
        }

        let service = service!
        let sent = Task<BidOutcome, Never> {
            do {
                switch request {
                case .bid(let amount): return .placed(try await service.placeBid(vehicleID: vehicleID, amount: amount))
                case .buyNow: return .placed(try await service.buyNow(vehicleID: vehicleID))
                }
            } catch let error as AuctionServiceError {
                return .failed(error)
            } catch {
                return .failed(.serverUnavailable)
            }
        }
        return await sent.value
    }

    /// Starts over: a new anchor now and an empty ledger. No notice and no events.
    /// Rival replies aren't saved, they're replayed, so the rival setting can only change together
    /// with an empty ledger. Changing it with bids on the books would rewrite their history.
    func resetDemo(rivalEnabled: Bool? = nil) {
        let resetAt = clock.now
        epoch += 1
        ledger = BuyerLedger(anchor: resetAt)
        if let rivalEnabled { self.rivalEnabled = rivalEnabled }
        save()
        windows = schedule.windows(anchor: ledger.anchor)
        now = resetAt
        notice = nil
        events = []
        refreshStates(emitEvents: false)
    }

    // MARK: The clock

    /// Moves `now` to the clock's time and publishes what changed. The tick task calls this once
    /// a second. Tests call it by hand after moving a manual clock.
    private func updateNowMinute() {
        let minute = Self.minute(of: now)
        if minute != nowMinute { nowMinute = minute }
    }

    private static func minute(of date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    func tick() {
        let time = clock.now
        if time != now { now = time }
        refreshStates(emitEvents: true)
    }

    // MARK: Inside

    /// A request has arrived at the "server": judge it and save it in one step, on the main actor.
    /// The time used is the later of the arrival and the store's own `now`, so a tick that ran
    /// just before can't make the saved action look older than what the screens already show.
    private func receive(_ request: BidRequest, vehicleID: String, at arrival: Date) -> Result<BidReceipt, AuctionServiceError> {
        if let sentIn = inFlightEpochs[vehicleID], sentIn != epoch {
            return .failure(.auctionsRestarted)
        }
        guard let vehicle = vehiclesByID[vehicleID], let window = windows[vehicleID] else {
            return .failure(.unknownVehicle)
        }
        let judgedAt = max(arrival, now)
        var updated = ledger
        let result = AuctionDesk.receive(
            request, vehicle: vehicle, window: window, ledger: &updated, rival: RivalBidder(isEnabled: rivalEnabled), now: judgedAt
        )
        guard case .success = result else { return result }
        // Write first. If the disk says no, the action isn't accepted.
        if savingEnabled {
            do {
                try writeLedger(updated)
            } catch {
                log.error("Couldn't save the ledger: \(error.localizedDescription)")
                return .failure(.couldNotSave)
            }
        }
        ledger = updated
        if judgedAt > now { now = judgedAt }
        refreshStates(emitEvents: true)
        return result
    }

    private func apply(_ loaded: [Vehicle]) {
        let schedule = AuctionSchedule(vehicles: loaded)
        self.schedule = schedule
        unscheduled = schedule.malformed
        var seen: Set<String> = []
        let scheduled = loaded.filter { schedule.starts[$0.id] != nil && seen.insert($0.id).inserted }

        let time = clock.now
        if !checkedAnchorAtLaunch {
            checkedAnchorAtLaunch = true
            if let newAnchor = schedule.newAnchor(replacing: ledger.anchor, now: time) {
                let hadBids = !ledger.actions.isEmpty
                epoch += 1
                ledger = BuyerLedger(anchor: newAnchor)
                save()
                notice = hadBids ? "Auctions restarted. Your earlier bids were cleared." : "Auctions restarted."
            }
        }

        vehicles = scheduled
        vehiclesByID = Dictionary(uniqueKeysWithValues: scheduled.map { ($0.id, $0) })
        windows = schedule.windows(anchor: ledger.anchor)
        now = time
        // On the first load there are no earlier states, so nothing is announced. On a refresh, a
        // change since the last tick (a rival reply, a lot ending) is announced as usual.
        refreshStates(emitEvents: true)
    }

    private func derive(_ vehicle: Vehicle, at time: Date) -> LotState {
        LotState.derive(
            vehicle: vehicle,
            window: windows[vehicle.id] ?? AuctionWindow(startsAt: .distantPast, endsAt: .distantPast),
            actions: ledger.actions(for: vehicle.id),
            rival: RivalBidder(isEnabled: rivalEnabled),
            now: time
        )
    }

    /// Recomputes every lot at `now`, updates only the lots that changed, and (when asked) turns the
    /// changes into events. The first look at a lot never produces an event.
    private func refreshStates(emitEvents: Bool) {
        var boxes: [String: LotBox] = [:]
        boxes.reserveCapacity(vehicles.count)
        var added: [AuctionEvent] = []
        for vehicle in vehicles {
            let new = derive(vehicle, at: now)
            if let box = lotBoxes[vehicle.id] {
                if box.state != new {
                    if emitEvents { added += AuctionEvent.changes(from: box.state, to: new) }
                    box.state = new
                }
                boxes[vehicle.id] = box
            } else {
                boxes[vehicle.id] = LotBox(new)
            }
        }
        lotBoxes = boxes
        if !added.isEmpty { events = Array((events + added).suffix(200)) }
    }

    private func connectionChanged(online: Bool) {
        let wasOnline = isOnline
        isOnline = online
        guard online, !wasOnline else { return }
        reconnectRefresh = Task { [weak self] in await self?.refresh() }
    }

    /// For the saves nobody is waiting on (first launch, reset, re-anchor). A failure is logged.
    private func save() {
        guard savingEnabled else { return }
        do {
            try writeLedger(ledger)
        } catch {
            log.error("Couldn't save the ledger: \(error.localizedDescription)")
        }
    }
}

/// The current state of one lot. Its own object so Observation tracks lots one by one.
@MainActor @Observable
private final class LotBox {
    var state: LotState

    init(_ state: LotState) {
        self.state = state
    }
}

/// Lets a closure be the ledger the service talks to.
private struct ClosureLedgerAccess: LedgerAccess {
    let handler: @Sendable (BidRequest, String, Date) async -> Result<BidReceipt, AuctionServiceError>

    init(handler: @escaping @Sendable (BidRequest, String, Date) async -> Result<BidReceipt, AuctionServiceError>) {
        self.handler = handler
    }

    func receive(_ request: BidRequest, vehicleID: String, at now: Date) async -> Result<BidReceipt, AuctionServiceError> {
        await handler(request, vehicleID, now)
    }
}

extension AuctionStore {
    /// The app's real store, built from launch arguments.
    static func live(_ configuration: LaunchConfiguration = .current) -> AuctionStore {
        // Launch arguments win for that launch. Otherwise what Settings saved last time.
        let defaults = UserDefaults.standard
        let savedProfile = defaults.string(forKey: SettingsKey.networkProfile).flatMap(NetworkProfile.init(rawValue:))
        let savedRival = defaults.object(forKey: SettingsKey.rivalEnabled) as? Bool
        return AuctionStore(
            clock: configuration.fixedNow.map { FixedClock($0) } ?? SystemClock(),
            ledgerStore: LedgerStore(fileURL: LedgerStore.defaultFileURL(fixedClock: configuration.fixedNow != nil)),
            network: NetworkMonitor(),
            networkProfile: configuration.networkProfile ?? savedProfile ?? .realistic,
            rivalEnabled: configuration.rivalEnabled ?? savedRival ?? true,
            resetLedger: configuration.resetLedger
        )
    }
}
