import Foundation
import Synchronization
import Testing
@testable import AuctionKit

/// Remembers every ledger written, and can be told to fail.
private final class FakeDisk: Sendable {
    private struct State {
        var writes: [BuyerLedger] = []
        var failing = false
    }

    private let state = Mutex(State())

    var writes: [BuyerLedger] { state.withLock { $0.writes } }
    func fail() { state.withLock { $0.failing = true } }

    func write(_ ledger: BuyerLedger) throws {
        struct DiskFull: Error {}
        try state.withLock {
            if $0.failing { throw DiskFull() }
            $0.writes.append(ledger)
        }
    }
}

struct AuctionBackendTests {
    let vehicles: [Vehicle]
    let schedule: AuctionSchedule
    let clock = ManualClock(now: try! Date("2026-12-12T15:00:00Z", strategy: .iso8601))

    init() throws {
        vehicles = try VehicleLoader.loadBundled()
        schedule = AuctionSchedule(vehicles: vehicles)
    }

    private func backend(_ disk: FakeDisk, ledger: BuyerLedger? = nil, needsSave: Bool = false, rival: Bool = false) -> AuctionBackend {
        AuctionBackend(
            ledger: ledger ?? BuyerLedger(anchor: clock.now, rivalEnabled: rival),
            needsSave: needsSave,
            savingEnabled: true,
            clock: clock,
            write: { try disk.write($0) }
        )
    }

    /// A live lot with room to bid the minimum, and that minimum.
    private func liveLot(anchor: Date) throws -> (Vehicle, Int) {
        let windows = schedule.windows(anchor: anchor)
        for vehicle in vehicles {
            let state = LotState.derive(vehicle: vehicle, window: windows[vehicle.id]!, actions: [], rival: RivalBidder(isEnabled: false), now: clock.now)
            if case .live = state.phase, state.minimumNextBid < (vehicle.buyNowPrice ?? .max) {
                return (vehicle, state.minimumNextBid)
            }
        }
        throw CancellationError()
    }

    @Test func anAcceptedBidIsWrittenThenKept() async throws {
        let disk = FakeDisk()
        let backend = backend(disk)
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)

        await backend.willSend(vehicleID: lot.id, epoch: 0)
        let result = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now)

        guard case .success(let receipt) = result else { Issue.record("expected success, got \(result)"); return }
        let snapshot = await backend.snapshot
        #expect(snapshot.ledger.actions == [receipt.action])
        #expect(disk.writes.last == snapshot.ledger)
        #expect(snapshot.revision == 1)
    }

    @Test func aFailedWriteLeavesTheLedgerAlone() async throws {
        let disk = FakeDisk()
        let backend = backend(disk)
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)
        let before = await backend.snapshot
        disk.fail()

        await backend.willSend(vehicleID: lot.id, epoch: 0)
        let result = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now)

        #expect(result == .failure(.couldNotSave))
        #expect(await backend.snapshot == before)
    }

    @Test func aRequestSentBeforeAResetIsRefused() async throws {
        let disk = FakeDisk()
        let backend = backend(disk, rival: true)
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)
        await backend.willSend(vehicleID: lot.id, epoch: 0)

        let reset = try await backend.reset(rivalEnabled: false)
        let result = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now)

        #expect(reset.epoch == 1)
        #expect(reset.ledger.rivalEnabled == false)
        #expect(result == .failure(.auctionsRestarted))
        #expect(await backend.snapshot.ledger.actions.isEmpty)
    }

    @Test func aResetThatCantBeSavedChangesNothing() async throws {
        let disk = FakeDisk()
        let backend = backend(disk, rival: true)
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)
        await backend.willSend(vehicleID: lot.id, epoch: 0)
        _ = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now)
        let before = await backend.snapshot
        #expect(before.ledger.actions.count == 1)
        disk.fail()

        await #expect(throws: AuctionServiceError.couldNotSave) { try await backend.reset(rivalEnabled: false) }
        #expect(await backend.snapshot == before)
    }

    @Test func aRequestNobodySentIsRefused() async throws {
        let backend = backend(FakeDisk())
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)

        let result = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now)

        #expect(result == .failure(.serverUnavailable))
        #expect(await backend.snapshot.ledger.actions.isEmpty)
    }

    @Test func theLaunchLedgerIsSavedOnceEvenWithoutAnInstall() async {
        let disk = FakeDisk()
        let backend = backend(disk, needsSave: true)
        await backend.saveLaunchLedger()
        await backend.saveLaunchLedger()
        #expect(disk.writes == [BuyerLedger(anchor: clock.now, rivalEnabled: false)])
    }

    @Test func theFirstInstallSavesTheLaunchLedgerAndReAnchorsWhenNothingIsLive() async throws {
        let disk = FakeDisk()
        let old = clock.now.addingTimeInterval(-30 * 24 * 3_600)
        let stale = BuyerLedger(anchor: old, actions: [.bid(vehicleID: "A-0001", amount: 20_000, at: old)], rivalEnabled: false)
        let backend = backend(disk, ledger: stale)

        let installed = await backend.install(vehicles, schedule: schedule)

        #expect(installed.reanchored)
        #expect(installed.clearedBids)
        #expect(installed.snapshot.ledger == BuyerLedger(anchor: clock.now, rivalEnabled: false))
        #expect(installed.snapshot.epoch == 1)
        #expect(disk.writes == [installed.snapshot.ledger])
        let again = await backend.install(vehicles, schedule: schedule)
        #expect(!again.reanchored)
        #expect(disk.writes.count == 1)
    }

    @Test func aRequestIsNeverJudgedEarlierThanTheClock() async throws {
        let disk = FakeDisk()
        let backend = backend(disk)
        _ = await backend.install(vehicles, schedule: schedule)
        let (lot, minimum) = try liveLot(anchor: clock.now)

        await backend.willSend(vehicleID: lot.id, epoch: 0)
        let result = await backend.receive(.bid(amount: minimum), vehicleID: lot.id, at: clock.now.addingTimeInterval(-0.5))

        guard case .success(let receipt) = result else { Issue.record("expected success"); return }
        #expect(receipt.acceptedAt == clock.now)
    }
}
