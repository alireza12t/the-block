import AuctionKit
import Foundation
import Synchronization
import Testing
@testable import TheBlock

@MainActor
final class FakeNetwork: NetworkStatus {
    var isOnline: Bool
    var onChange: (@MainActor (Bool) -> Void)?

    init(online: Bool = true) {
        isOnline = online
    }

    func start() {}
    func stop() {}

    func set(online: Bool) {
        isOnline = online
        onChange?(online)
    }
}

/// An inventory service that fails a set number of loads first, and counts them. Bids always
/// fail as unavailable; these tests don't bid through it.
actor FlakyInventoryService: AuctionService {
    private let vehicles: [Vehicle]
    private var remainingFailures: Int
    private let failingAfter: Int?
    private(set) var loads = 0

    /// - Parameters:
    ///   - failures: how many loads fail before they start working.
    ///   - failingAfter: if set, every load after this many fails.
    init(vehicles: [Vehicle], failingFirst failures: Int = 0, failingAfter: Int? = nil) {
        self.vehicles = vehicles
        remainingFailures = failures
        self.failingAfter = failingAfter
    }

    func loadInventory() async throws -> [Vehicle] {
        loads += 1
        if let failingAfter, loads > failingAfter { throw AuctionServiceError.serverUnavailable }
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw AuctionServiceError.serverUnavailable
        }
        return vehicles
    }

    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        throw AuctionServiceError.serverUnavailable
    }

    func buyNow(vehicleID: String) async throws -> BidReceipt {
        throw AuctionServiceError.serverUnavailable
    }
}

/// An inventory service that holds each load at a gate, then throws if its caller was cancelled
/// meanwhile, like the simulated service's network delay does.
actor GatedInventoryService: AuctionService {
    let gate = Gate()
    private let vehicles: [Vehicle]

    init(vehicles: [Vehicle]) {
        self.vehicles = vehicles
    }

    func loadInventory() async throws -> [Vehicle] {
        await gate.wait()
        try Task.checkCancellation()
        return vehicles
    }

    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        throw AuctionServiceError.serverUnavailable
    }

    func buyNow(vehicleID: String) async throws -> BidReceipt {
        throw AuctionServiceError.serverUnavailable
    }
}

/// A temp folder, a manual clock and a fake network, and a way to open stores on the same ledger file.
@MainActor
final class StoreWorld {
    static let launchTime = try! Date("2026-12-12T15:00:00Z", strategy: .iso8601)

    let folder: URL
    let clock = ManualClock(now: StoreWorld.launchTime)
    let network: FakeNetwork

    init(online: Bool = true) {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("TheBlockTests-\(UUID().uuidString)", isDirectory: true)
        network = FakeNetwork(online: online)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    var ledgerStore: LedgerStore { LedgerStore(fileURL: folder.appendingPathComponent("TheBlock/ledger.json")) }

    func makeStore(
        rival: Bool = false,
        profile: NetworkProfile = .instant,
        resetLedger: Bool = false,
        serviceFactory: ((AuctionStore.ServiceDependencies) -> any AuctionService)? = nil,
        ledgerWriter: (@Sendable (BuyerLedger) throws -> Void)? = nil,
        retriesFailedLoads: Bool = false
    ) -> AuctionStore {
        AuctionStore(
            clock: clock,
            ledgerStore: ledgerStore,
            network: network,
            networkProfile: profile,
            rivalEnabled: rival,
            resetLedger: resetLedger,
            ledgerWriter: ledgerWriter,
            retriesFailedLoads: retriesFailedLoads,
            serviceFactory: serviceFactory
        )
    }

    /// The ledger as saved on disk right now.
    func savedLedger() throws -> BuyerLedger {
        try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: Data(contentsOf: ledgerStore.fileURL))
    }
}

extension AuctionStore {
    /// A live lot the buyer could bid the minimum on, optionally one the rival answers.
    func liveLot(rivalAnswers: Bool = false) -> Vehicle? {
        vehicles.first { vehicle in
            let state = state(for: vehicle)
            guard case .live = state.phase, state.leader != .buyer else { return false }
            guard state.minimumNextBid < (vehicle.buyNowPrice ?? .max) else { return false }
            guard rivalAnswers else { return true }
            guard let window = windows[vehicle.id] else { return false }
            return RivalBidder().reply(toBuyerBid: state.minimumNextBid, placedAt: now, vehicle: vehicle, window: window) != nil
        }
    }
}

/// A door that tests open and close. Anything that calls `wait()` while it is closed stays there.
actor Gate {
    private var isOpen = true
    private var waiters: [CheckedContinuation<Void, Never>] = []

    var waiting: Int { waiters.count }

    func close() { isOpen = false }

    func open() {
        isOpen = true
        let released = waiters
        waiters = []
        for waiter in released { waiter.resume() }
    }

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

/// Waits at the gate before every sleep, so a test can freeze a request in the middle of its delay.
struct GatedClock: AuctionClock {
    let base: ManualClock
    let gate: Gate

    var now: Date { base.now }

    func sleep(for seconds: TimeInterval) async throws {
        await gate.wait()
        try await base.sleep(for: seconds)
    }
}

/// Holds every bid at the gate, then fails it.
actor GatedService: AuctionService {
    let gate: Gate

    init(gate: Gate) {
        self.gate = gate
    }

    func loadInventory() async throws -> [Vehicle] { try VehicleLoader.loadBundled() }

    func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        await gate.wait()
        throw AuctionServiceError.serverUnavailable
    }

    func buyNow(vehicleID: String) async throws -> BidReceipt {
        await gate.wait()
        throw AuctionServiceError.serverUnavailable
    }
}

/// A clock whose sleep takes a few real milliseconds and then moves `now` forward, so a real tick loop can run in a test.
final class StepClock: AuctionClock {
    private let time: Mutex<Date>

    init(now: Date) {
        time = Mutex(now)
    }

    var now: Date { time.withLock { $0 } }

    func sleep(for seconds: TimeInterval) async throws {
        try await Task.sleep(for: .milliseconds(5))
        time.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

final class Flag: Sendable {
    private let value = Mutex(false)
    var isSet: Bool { value.withLock { $0 } }
    func set() { value.withLock { $0 = true } }
}

/// Collects what the code under test hands to a closure.
@MainActor
final class Recorded<Value> {
    var values: [Value] = []
}

/// Polls until `condition` is true. After two seconds it gives up and fails the test.
@MainActor
func waitUntil(
    _ condition: @MainActor () -> Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    for _ in 0..<400 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
    Issue.record("Timed out waiting for a condition", sourceLocation: sourceLocation)
}
