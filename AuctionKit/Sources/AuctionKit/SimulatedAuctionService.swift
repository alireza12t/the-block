import Foundation

/// A fake server. Each call waits a random time, may fail, and otherwise is judged when it
/// "arrives" (after the wait), against the ledger as it is then. A failed request never touches
/// the ledger.
///
/// Every call draws three random numbers, in this order: the delay, the failure roll, and which
/// failure to use if it fails. A seeded generator gives repeatable runs.
public actor SimulatedAuctionService: AuctionService {
    private let inventory: @Sendable () async throws -> [Vehicle]
    private let ledger: any LedgerAccess
    private let clock: any AuctionClock
    private let profile: @Sendable () async -> NetworkProfile
    private let isOnline: @Sendable () async -> Bool
    private let takeForcedFailure: @Sendable () async -> Bool
    private var random: any RandomNumberGenerator & Sendable
    /// True until the first inventory load is through, when `sparesFirstLoad` was asked for.
    private var sparesNextLoad: Bool

    /// - Parameters:
    ///   - inventory: where the vehicles come from (the bundled file in the app).
    ///   - profile: asked on every call, so a Settings change applies to the next request.
    ///   - isOnline: asked before the wait and again on arrival. Offline fails at once.
    ///   - takeForcedFailure: asked once per bid or Buy now, after its wait. When it says yes (and
    ///     clears itself), that one request fails as unavailable. It never makes a random draw, so
    ///     seeded runs keep their order. Loading the inventory never asks.
    ///   - sparesFirstLoad: the first inventory load waits as usual but never takes the profile's
    ///     random failure, so the demo opens on the list. Later loads and every bid fail as usual.
    ///     Being offline still fails it.
    public init(
        inventory: @escaping @Sendable () async throws -> [Vehicle],
        ledger: any LedgerAccess,
        clock: any AuctionClock,
        profile: @escaping @Sendable () async -> NetworkProfile = { .realistic },
        isOnline: @escaping @Sendable () async -> Bool = { true },
        takeForcedFailure: @escaping @Sendable () async -> Bool = { false },
        random: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator(),
        sparesFirstLoad: Bool = false
    ) {
        self.sparesNextLoad = sparesFirstLoad
        self.inventory = inventory
        self.ledger = ledger
        self.clock = clock
        self.profile = profile
        self.isOnline = isOnline
        self.takeForcedFailure = takeForcedFailure
        self.random = random
    }

    public func loadInventory() async throws -> [Vehicle] {
        let spared = sparesNextLoad
        sparesNextLoad = false
        try await goThroughNetwork(\.inventory, sparesFailure: spared)
        return try await inventory()
    }

    public func placeBid(vehicleID: String, amount: Int) async throws -> BidReceipt {
        try await send(.bid(amount: amount), vehicleID: vehicleID)
    }

    public func buyNow(vehicleID: String) async throws -> BidReceipt {
        try await send(.buyNow, vehicleID: vehicleID)
    }

    private func send(_ request: BidRequest, vehicleID: String) async throws -> BidReceipt {
        try await goThroughNetwork(\.bid)
        // Failed on the way: it never reaches the ledger, so nothing is saved.
        if await takeForcedFailure() { throw AuctionServiceError.serverUnavailable }
        // The request arrives now. Judge it and save it against this exact moment.
        switch await ledger.receive(request, vehicleID: vehicleID, at: clock.now) {
        case .success(let receipt): return receipt
        case .failure(let error): throw error
        }
    }

    /// The trip to the server: fail at once when offline, wait, then maybe fail.
    /// `sparesFailure` skips only the random failure. The draws still happen, so seeded runs keep their order.
    private func goThroughNetwork(_ timing: KeyPath<NetworkProfile, NetworkProfile.Timing>, sparesFailure: Bool = false) async throws {
        guard await isOnline() else { throw AuctionServiceError.offline }
        let timing = await profile()[keyPath: timing]
        let delay = timing.delay.lowerBound + unitRandom() * (timing.delay.upperBound - timing.delay.lowerBound)
        let failureRoll = unitRandom()
        let failure: AuctionServiceError = unitRandom() < 0.5 ? .timedOut : .serverUnavailable
        if delay > 0 {
            try await clock.sleep(for: delay)
        }
        // The connection can drop while the request is on the way.
        guard await isOnline() else { throw AuctionServiceError.offline }
        if !sparesFailure, failureRoll < timing.failureRate { throw failure }
    }

    /// A number from 0 up to, not including, 1.
    private func unitRandom() -> Double {
        Double(random.next() >> 11) / Double(1 << 53)
    }
}
