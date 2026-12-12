import AuctionKit
import Foundation
@testable import TheBlock

@MainActor
final class FakeNetwork: NetworkStatus {
    var isOnline: Bool
    var onChange: (@MainActor (Bool) -> Void)?

    init(online: Bool = true) {
        isOnline = online
    }

    func start() {}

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
        serviceFactory: ((AuctionStore.ServiceDependencies) -> any AuctionService)? = nil
    ) -> AuctionStore {
        AuctionStore(
            clock: clock,
            ledgerStore: ledgerStore,
            network: network,
            networkProfile: profile,
            rivalEnabled: rival,
            resetLedger: resetLedger,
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
