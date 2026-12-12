import AuctionKit
import Foundation

/// What the list shows for one query: the vehicles in the selected segment, in order, and how many
/// each segment has once search and filters are applied (so an empty segment can point to a full one).
struct InventoryResults {
    let shown: [Vehicle]
    let counts: [AuctionPhase: Int]
    let indexByID: [String: Int]

    init(vehicles: [Vehicle], states: [String: LotState], windows: [String: AuctionWindow], query: InventoryQuery) {
        // The query's closures can't touch the store, so they read this snapshot.
        let lookups = InventoryQuery.Lookups(
            phase: { states[$0.id]?.phase.kind ?? .ended },
            window: { windows[$0.id] ?? AuctionWindow(startsAt: .distantPast, endsAt: .distantPast) },
            currentPrice: { vehicle in states[vehicle.id].map { $0.currentBid ?? $0.startingBid } ?? vehicle.startingBid },
            reserveMetOrNone: { states[$0.id]?.reserveStatus != .notMet }
        )
        var everyPhase = query
        everyPhase.phase = nil
        // Buy now is judged from the lot's state (not taken, not passed), not from the static price.
        everyPhase.hasBuyNow = false
        var all = everyPhase.results(from: vehicles, lookups: lookups)
        if query.hasBuyNow { all = all.filter { states[$0.id]?.buyNowPriceInPlay != nil } }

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

/// Which photos to warm up as a row appears: the next few rows below it.
enum PrefetchPlan {
    static let lookahead = 6

    static func urls(after index: Int, in vehicles: [Vehicle], count: Int = lookahead) -> [URL] {
        guard index + 1 < vehicles.count else { return [] }
        return vehicles[(index + 1)..<min(vehicles.count, index + 1 + count)].compactMap { $0.imageURLs.first }
    }
}
