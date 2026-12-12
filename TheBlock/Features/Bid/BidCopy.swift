import AuctionKit
import Foundation

/// A message for the detail screen after a bid or Buy now: the result, or why nothing happened.
struct BidResultBanner: Identifiable, Equatable {
    enum Kind: Equatable { case success, problem }

    let id = UUID()
    let kind: Kind
    let message: String
    /// For a placed bid: the amount. The banner says "You're winning", so it goes away once that stops being true.
    let bidAmount: Int?

    /// Whether the lot has moved on since this banner was made: the rival outbid the buyer, or the auction ended.
    func isStale(for state: LotState) -> Bool {
        guard let bidAmount else { return false }
        guard case .live = state.phase else { return true }
        return !(state.leader == .buyer && state.currentBid == bidAmount)
    }
}

/// What a failed request means for the open sheet.
struct BidFailurePlan: Equatable {
    enum Action: Equatable {
        /// Nothing was placed and trying again can work. Keep the same amount.
        case tryAgain
        /// The rules said no, but the lot is still open. Show the message and move to the new minimum.
        case stay
        /// The lot can't take this any more. Close the sheet and say why on the detail screen.
        case close
    }

    let action: Action
    let message: String

    /// - Parameter lot: the lot as it is now, after the failure.
    static func make(for error: AuctionServiceError, request: BidRequest, lot: LotState?) -> BidFailurePlan {
        let message = BidCopy.failureText(for: error, request: request)
        let action: Action = switch error {
        case .offline, .timedOut, .serverUnavailable, .couldNotSave:
            .tryAgain
        case .requestInProgress:
            .stay
        case .unknownVehicle, .auctionsRestarted:
            .close
        case .bidRejected(let reason):
            switch reason {
            case .ok, .belowMinimum, .notAStep, .atOrAboveBuyNow: .stay
            case .notOpenYet, .ended, .alreadyLeading, .alreadyBought: .close
            }
        case .buyNowRejected(let reason):
            switch reason {
            case .ok, .notOpenYet, .ended, .alreadyBought, .noBuyNowPrice, .bidReachedBuyNow: .close
            }
        }
        // Staying only makes sense when there is still a bid to place.
        if action == .stay, case .bid = request, lot.flatMap(BidAmounts.limits(for:)) == nil {
            return BidFailurePlan(action: .close, message: message)
        }
        return BidFailurePlan(action: action, message: message)
    }
}

/// Every sentence the bid and Buy now sheets show, as pure functions.
enum BidCopy {
    static let bindingNote = "Bids are binding: if you win, you agree to buy at this price. Fees and transport are extra."
    static let sendingBid = "Placing bid…"
    static let sendingBuyNow = "Buying…"
    /// The button text while a request is out. `fallback` covers the moment the store has finished but the sheet hasn't.
    static func sendingTitle(for request: BidRequest?, fallback: String) -> String {
        switch request {
        case .bid: sendingBid
        case .buyNow: sendingBuyNow
        case nil: fallback
        }
    }

    static let offlineReason = "Bidding is paused while you're offline."

    static func confirmBid(_ amount: Int, locale: Locale = .current) -> String {
        "Place bid of \(AuctionFormat.price(amount, locale: locale))"
    }

    static func confirmBuyNow(_ price: Int, locale: Locale = .current) -> String {
        "Buy now for \(AuctionFormat.price(price, locale: locale))"
    }

    static func buyNowNote(price: Int, locale: Locale = .current) -> String {
        "This ends the auction and you buy the car for \(AuctionFormat.price(price, locale: locale)). Fees and transport are extra."
    }

    // MARK: The range, in words

    /// Where the minimum comes from and what the top is, so no one has to guess why the number is stuck.
    static func rangeExplanation(for limits: BidLimits, state: LotState, locale: Locale = .current) -> String {
        let minimum = AuctionFormat.price(limits.minimum, locale: locale)
        let step = AuctionFormat.price(BidAmounts.step, locale: locale)
        var text: String
        if let current = state.currentBid {
            text = "The minimum is \(minimum), one \(step) step above the current bid of \(AuctionFormat.price(current, locale: locale))."
        } else {
            text = "The minimum is \(minimum), the starting bid."
        }
        text += " Bids go up in \(step) steps."
        if let maximum = limits.maximum, let buyNow = state.buyNowPriceInPlay {
            text += " The most you can bid is \(AuctionFormat.price(maximum, locale: locale)). To pay \(AuctionFormat.price(buyNow, locale: locale)) or more, use Buy now."
        } else {
            text += " There's no maximum on this car."
        }
        return text
    }

    // MARK: When the button is off

    /// Why the bid can't be sent, or nil when it can.
    static func bidUnavailableReason(state: LotState, isOnline: Bool) -> String? {
        switch state.phase {
        case .ended: return "This auction has ended. Bids can't be placed."
        case .upcoming: return "This auction hasn't opened yet."
        case .live: break
        }
        if state.leader == .buyer { return "You're already the high bidder." }
        if BidAmounts.limits(for: state) == nil { return "Bids can't go higher. Use Buy now." }
        if !isOnline { return offlineReason }
        return nil
    }

    static func buyNowUnavailableReason(state: LotState, isOnline: Bool) -> String? {
        switch state.phase {
        case .ended: return "This auction has ended. Buy now is closed."
        case .upcoming: return "This auction hasn't opened yet."
        case .live: break
        }
        if state.buyNowPriceInPlay == nil { return "Buy now isn't available any more." }
        if !isOnline { return "Buying is paused while you're offline." }
        return nil
    }

    // MARK: Results

    /// "Bid placed. You're winning at $34,100." If the lot already moved on, it just says what was placed.
    static func successBanner(for receipt: BidReceipt, request: BidRequest, locale: Locale = .current) -> BidResultBanner {
        switch request {
        case .bid(let amount):
            let price = AuctionFormat.price(amount, locale: locale)
            let winning = receipt.lot.leader == .buyer && receipt.lot.currentBid == amount
            return BidResultBanner(
                kind: .success,
                message: winning ? "Bid placed. You're winning at \(price)." : "Bid placed at \(price).",
                bidAmount: winning ? amount : nil
            )
        case .buyNow:
            let price = AuctionFormat.price(receipt.lot.currentBid ?? receipt.lot.buyNowPrice ?? 0, locale: locale)
            return BidResultBanner(
                kind: .success,
                message: "You bought it for \(price). The auction is closed.",
                bidAmount: nil
            )
        }
    }

    static func problemBanner(_ message: String) -> BidResultBanner {
        BidResultBanner(kind: .problem, message: message, bidAmount: nil)
    }

    /// The service's sentence, plus a closing line where it doesn't already say nothing happened.
    static func failureText(for error: AuctionServiceError, request: BidRequest) -> String {
        let message = error.message(for: request)
        let closing: String? = switch error {
        case .bidRejected(let reason):
            switch reason {
            case .ok, .alreadyBought: nil
            case .notOpenYet, .ended, .belowMinimum, .notAStep, .alreadyLeading, .atOrAboveBuyNow: "Your bid wasn't placed."
            }
        case .buyNowRejected(let reason):
            switch reason {
            case .ok, .alreadyBought: nil
            case .notOpenYet, .ended, .noBuyNowPrice, .bidReachedBuyNow: "Your purchase wasn't made."
            }
        case .offline, .timedOut, .serverUnavailable, .unknownVehicle, .requestInProgress, .auctionsRestarted, .couldNotSave:
            nil
        }
        guard let closing else { return message }
        return "\(message) \(closing)"
    }

    /// Shown when "Try again" would send a different amount than the one that failed.
    static func amountChanged(to amount: Int, locale: Locale = .current) -> String {
        "The amount changed to \(AuctionFormat.price(amount, locale: locale)). Check it, then place your bid."
    }
}
