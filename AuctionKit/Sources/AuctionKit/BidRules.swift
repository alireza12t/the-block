import Foundation

public enum BidValidation: Sendable, Hashable {
    case ok
    case notOpenYet
    case ended
    case belowMinimum(minimum: Int)
    /// Bids go up in whole $100 steps above the minimum.
    case notAStep
    /// The buyer is already the high bidder.
    case alreadyLeading
    /// The highest allowed bid is the buy now price minus $100. Suggest Buy now instead.
    case atOrAboveBuyNow
    case alreadyBought
}

public enum BuyNowValidation: Sendable, Hashable {
    case ok
    case notOpenYet
    case ended
    case alreadyBought
    /// The lot has no buy now price.
    case noBuyNowPrice
    /// The current bid has reached the buy now price, so Buy now is gone.
    case bidReachedBuyNow
}

public enum BidRules {
    /// A flat $100 step, the only real OPENLANE increment we saw (decision 5).
    public static let increment = 100

    public static func minimumNextBid(currentBid: Int?, startingBid: Int) -> Int {
        guard let currentBid else { return startingBid }
        return currentBid + increment
    }

    /// Checks a bid against the lot as it is at `now`. `state` may have been derived a moment earlier,
    /// so the phase is read from the window at `now` (the auction can end while the sheet is open).
    /// Pass the moment the request arrives, and save the accepted action with that same date.
    public static func validate(amount: Int, state: LotState, now: Date) -> BidValidation {
        if state.isBought { return .alreadyBought }
        switch state.window.phase(at: now) {
        case .upcoming: return .notOpenYet
        case .ended: return .ended
        case .live: break
        }
        if state.leader == .buyer { return .alreadyLeading }
        return checkAmount(amount, minimum: state.minimumNextBid, buyNowCap: state.buyNowPriceInPlay)
    }

    /// The amount checks alone. The replay in `LotState.derive` uses this for rival replies too,
    /// so both sides of the auction follow the same steps.
    static func checkAmount(_ amount: Int, minimum: Int, buyNowCap: Int?) -> BidValidation {
        if let buyNowCap, amount >= buyNowCap { return .atOrAboveBuyNow }
        if amount < minimum { return .belowMinimum(minimum: minimum) }
        if (amount - minimum) % increment != 0 { return .notAStep }
        return .ok
    }

    /// Same timing rule as `validate`: save the accepted action with this `now`.
    public static func validateBuyNow(state: LotState, now: Date) -> BuyNowValidation {
        if state.isBought { return .alreadyBought }
        switch state.window.phase(at: now) {
        case .upcoming: return .notOpenYet
        case .ended: return .ended
        case .live: break
        }
        guard state.buyNowPrice != nil else { return .noBuyNowPrice }
        guard state.buyNowPriceInPlay != nil else { return .bidReachedBuyNow }
        return .ok
    }
}
