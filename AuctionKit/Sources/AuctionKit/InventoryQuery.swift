import Foundation

/// Search, filter and sort for the inventory list. Pure: everything that depends on time or bid state
/// comes in through `Lookups`, so this file knows nothing about schedules or lot state.
public struct InventoryQuery: Sendable, Equatable {
    public enum SortOrder: String, Sendable, CaseIterable, Identifiable {
        case endingSoonest
        case newestListed
        case priceLowToHigh
        case priceHighToLow
        case lowestKm

        public var id: String { rawValue }

        /// The price sorts are the only ones that read `Lookups.currentPrice`.
        public var usesPrice: Bool { self == .priceLowToHigh || self == .priceHighToLow }

        public var title: String {
            switch self {
            case .endingSoonest: "Ending soonest"
            case .newestListed: "Newest listed"
            case .priceLowToHigh: "Price: low to high"
            case .priceHighToLow: "Price: high to low"
            case .lowestKm: "Lowest km"
            }
        }
    }

    /// What the query needs to know about a vehicle that the vehicle itself doesn't say.
    public struct Lookups: Sendable {
        public var phase: @Sendable (Vehicle) -> AuctionPhase
        public var window: @Sendable (Vehicle) -> AuctionWindow
        public var currentPrice: @Sendable (Vehicle) -> Int
        /// True when the reserve is met, or the lot has no reserve.
        public var reserveMetOrNone: @Sendable (Vehicle) -> Bool
        /// True when the buyer can still take Buy now (not bought, not passed by the bidding).
        public var buyNowInPlay: @Sendable (Vehicle) -> Bool

        public init(
            phase: @escaping @Sendable (Vehicle) -> AuctionPhase,
            window: @escaping @Sendable (Vehicle) -> AuctionWindow,
            currentPrice: @escaping @Sendable (Vehicle) -> Int = { $0.currentBid ?? $0.startingBid },
            reserveMetOrNone: @escaping @Sendable (Vehicle) -> Bool = { vehicle in
                guard let reserve = vehicle.reservePrice else { return true }
                return (vehicle.currentBid ?? 0) >= reserve
            },
            buyNowInPlay: @escaping @Sendable (Vehicle) -> Bool = { $0.buyNowPrice != nil }
        ) {
            self.phase = phase
            self.window = window
            self.currentPrice = currentPrice
            self.reserveMetOrNone = reserveMetOrNone
            self.buyNowInPlay = buyNowInPlay
        }
    }

    public var searchText: String
    /// Matched case-insensitively against `Vehicle.bodyStyle`. Empty means any.
    public var bodyStyles: Set<String>
    public var cleanTitleOnly: Bool
    public var hasBuyNow: Bool
    public var reserveMetOrNone: Bool
    /// The Live / Upcoming / Ended segment. Nil shows every phase.
    public var phase: AuctionPhase?
    public var sort: SortOrder

    public init(
        searchText: String = "",
        bodyStyles: Set<String> = [],
        cleanTitleOnly: Bool = false,
        hasBuyNow: Bool = false,
        reserveMetOrNone: Bool = false,
        phase: AuctionPhase? = nil,
        sort: SortOrder = .endingSoonest
    ) {
        self.searchText = searchText
        self.bodyStyles = bodyStyles
        self.cleanTitleOnly = cleanTitleOnly
        self.hasBuyNow = hasBuyNow
        self.reserveMetOrNone = reserveMetOrNone
        self.phase = phase
        self.sort = sort
    }

    /// How many filters from the filter sheet are on. Search, phase and sort don't count.
    public var activeFilterCount: Int {
        (bodyStyles.isEmpty ? 0 : 1) + (cleanTitleOnly ? 1 : 0) + (hasBuyNow ? 1 : 0) + (reserveMetOrNone ? 1 : 0)
    }

    public func results(from vehicles: [Vehicle], lookups: Lookups) -> [Vehicle] {
        let tokens = Self.searchTokens(searchText)
        let styles = Set(bodyStyles.map(Self.normalize))

        let kept = vehicles.filter { vehicle in
            if let phase, lookups.phase(vehicle) != phase { return false }
            if !styles.isEmpty, !styles.contains(Self.normalize(vehicle.bodyStyle)) { return false }
            if cleanTitleOnly, Self.normalize(vehicle.titleStatus) != "clean" { return false }
            if hasBuyNow, !lookups.buyNowInPlay(vehicle) { return false }
            if reserveMetOrNone, !lookups.reserveMetOrNone(vehicle) { return false }
            return tokens.isEmpty || Self.matches(vehicle, tokens: tokens)
        }
        return sorted(kept, lookups: lookups)
    }

    // MARK: Sorting

    private func sorted(_ vehicles: [Vehicle], lookups: Lookups) -> [Vehicle] {
        switch sort {
        case .endingSoonest:
            // Ended lots go last, most recently ended first, so the Ended list reads newest to oldest.
            vehicles.sorted { a, b in
                let aEnded = lookups.phase(a) == .ended
                let bEnded = lookups.phase(b) == .ended
                let aEnd = lookups.window(a).endsAt
                let bEnd = lookups.window(b).endsAt
                if aEnded != bEnded { return !aEnded }
                if aEnd != bEnd { return aEnded ? aEnd > bEnd : aEnd < bEnd }
                return Self.tieBreak(a, b)
            }
        case .newestListed:
            vehicles.sorted { a, b in
                let aStart = lookups.window(a).startsAt
                let bStart = lookups.window(b).startsAt
                return aStart != bStart ? aStart > bStart : Self.tieBreak(a, b)
            }
        case .priceLowToHigh:
            vehicles.sorted { a, b in
                let aPrice = lookups.currentPrice(a)
                let bPrice = lookups.currentPrice(b)
                return aPrice != bPrice ? aPrice < bPrice : Self.tieBreak(a, b)
            }
        case .priceHighToLow:
            vehicles.sorted { a, b in
                let aPrice = lookups.currentPrice(a)
                let bPrice = lookups.currentPrice(b)
                return aPrice != bPrice ? aPrice > bPrice : Self.tieBreak(a, b)
            }
        case .lowestKm:
            vehicles.sorted { a, b in
                a.odometerKm != b.odometerKm ? a.odometerKm < b.odometerKm : Self.tieBreak(a, b)
            }
        }
    }

    /// Same lot number order every time, so equal values never shuffle.
    private static func tieBreak(_ a: Vehicle, _ b: Vehicle) -> Bool {
        a.lot != b.lot ? a.lot < b.lot : a.id < b.id
    }

    // MARK: Search

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func squashed(_ text: String) -> String {
        String(normalize(text).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    static func searchTokens(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }.filter { !$0.isEmpty }
    }

    /// Every word typed must appear in at least one of make, model, trim, VIN or lot. "a0004" finds lot "A-0004".
    private static func matches(_ vehicle: Vehicle, tokens: [String]) -> Bool {
        let fields = [vehicle.make, vehicle.model, vehicle.trim, vehicle.vin, vehicle.lot]
        let plain = fields.map(normalize)
        let squashedFields = fields.map(squashed)
        return tokens.allSatisfy { token in
            if plain.contains(where: { $0.contains(token) }) { return true }
            let compact = squashed(token)
            return !compact.isEmpty && squashedFields.contains { $0.contains(compact) }
        }
    }
}
