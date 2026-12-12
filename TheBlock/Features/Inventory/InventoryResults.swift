import AuctionKit
import Foundation

/// What the list shows for one query: the vehicles in the selected segment, in order, and how many
/// each segment has once search and filters are applied (so an empty segment can point to a full one).
struct InventoryResults {
    let shown: [Vehicle]
    let counts: [AuctionPhase: Int]
    let indexByID: [String: Int]

    /// - Parameters:
    ///   - facts: each lot's `LotListFacts` (phase, window, Buy now, reserve).
    ///   - prices: each lot's current price. Only the price sorts need it; nil uses the seed price.
    init(vehicles: [Vehicle], facts: [String: LotListFacts], prices: [String: Int]?, query: InventoryQuery) {
        // The query's closures can't touch the store, so they read these copies.
        let lookups = InventoryQuery.Lookups(
            phase: { facts[$0.id]?.phase ?? .ended },
            window: { facts[$0.id]?.window ?? AuctionWindow(startsAt: .distantPast, endsAt: .distantPast) },
            currentPrice: { prices?[$0.id] ?? $0.currentBid ?? $0.startingBid },
            reserveMetOrNone: { facts[$0.id]?.reserveMetOrNone ?? true },
            buyNowInPlay: { facts[$0.id]?.buyNowInPlay ?? false }
        )
        var everyPhase = query
        everyPhase.phase = nil
        let all = everyPhase.results(from: vehicles, lookups: lookups)

        var counts: [AuctionPhase: Int] = [.live: 0, .upcoming: 0, .ended: 0]
        for vehicle in all { counts[lookups.phase(vehicle), default: 0] += 1 }
        self.counts = counts

        // `all` is sorted already, and filtering keeps the order.
        let shown = query.phase.map { phase in all.filter { lookups.phase($0) == phase } } ?? all
        self.shown = shown
        indexByID = Dictionary(uniqueKeysWithValues: shown.enumerated().map { ($1.id, $0) })
    }

    func count(_ phase: AuctionPhase) -> Int { counts[phase] ?? 0 }
}

/// The last results and what they were built from, so the list only filters and sorts again when
/// the query or the facts it reads change. The list updates it from inside `body` on purpose: it
/// isn't observable, so writing to it never triggers another redraw.
@MainActor
final class InventoryResultsCache {
    struct Key: Equatable {
        let query: InventoryQuery
        let factsRevision: Int
        /// Nil when the sort doesn't use prices.
        let pricesRevision: Int?
    }

    private var key: Key?
    private var cached: InventoryResults?

    func results(for key: Key, build: () -> InventoryResults) -> InventoryResults {
        if let cached, key == self.key { return cached }
        let built = build()
        self.key = key
        cached = built
        return built
    }
}

/// Which photos to warm up as a row appears: the next few rows below it.
enum PrefetchPlan {
    static let lookahead = 6

    static func urls(after index: Int, in vehicles: [Vehicle], count: Int = lookahead) -> [URL] {
        guard index + 1 < vehicles.count else { return [] }
        return vehicles[(index + 1)..<min(vehicles.count, index + 1 + count)].compactMap { $0.imageURLs.first }
    }
}
