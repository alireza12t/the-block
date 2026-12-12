import AuctionKit

/// The bids the buyer may place on a lot right now. Every amount between `minimum` and `maximum`
/// in whole steps is allowed.
struct BidLimits: Equatable {
    let minimum: Int
    /// The highest allowed bid while Buy now is in play (one step under it), else nil: no cap.
    let maximum: Int?
}

/// Amount stepping for the bid sheet, as pure functions. There is no typed amount (decision 14),
/// so these are the only ways an amount changes, and every result is a bid the rules accept.
enum BidAmounts {
    static let step = BidRules.increment
    /// The quick chips, each adding to the amount on screen.
    static let chips = [100, 500, 1_000]

    /// Nil when no bid is possible: not live, the buyer already leads, or the minimum has reached
    /// the Buy now price (Buy now is the only way left).
    static func limits(for state: LotState) -> BidLimits? {
        guard case .live = state.phase, state.leader != .buyer, !state.isBought else { return nil }
        let minimum = state.minimumNextBid
        guard let cap = state.buyNowPriceInPlay else { return BidLimits(minimum: minimum, maximum: nil) }
        guard minimum < cap else { return nil }
        // The rules reject any bid at or above the Buy now price, so the last step below it is the top.
        return BidLimits(minimum: minimum, maximum: minimum + (cap - 1 - minimum) / step * step)
    }

    /// The nearest allowed amount: raised to the minimum, rounded down to a step, cut to the maximum.
    static func clamp(_ amount: Int, to limits: BidLimits) -> Int {
        let atLeastMinimum = max(amount, limits.minimum)
        let onStep = limits.minimum + (atLeastMinimum - limits.minimum) / step * step
        guard let maximum = limits.maximum else { return onStep }
        return min(onStep, maximum)
    }

    static func raised(_ amount: Int, by delta: Int, in limits: BidLimits) -> Int {
        clamp(amount + delta, to: limits)
    }

    static func lowered(_ amount: Int, in limits: BidLimits) -> Int {
        clamp(amount - step, to: limits)
    }

    static func canRaise(_ amount: Int, in limits: BidLimits) -> Bool {
        raised(amount, by: step, in: limits) > amount
    }

    static func canLower(_ amount: Int, in limits: BidLimits) -> Bool {
        lowered(amount, in: limits) < amount
    }
}
