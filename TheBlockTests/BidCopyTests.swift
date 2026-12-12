import AuctionKit
import Foundation
import Testing
@testable import TheBlock

private let us = Locale(identifier: "en_US")

@Suite("Bid copy")
struct BidCopyTests {
    @Test func confirmButtonsSayWhatTheyDo() {
        #expect(BidCopy.confirmBid(34_100, locale: us) == "Place bid of $34,100")
        #expect(BidCopy.confirmBuyNow(51_500, locale: us) == "Buy now for $51,500")
        #expect(BidCopy.sendingBid == "Placing bid…")
        #expect(BidCopy.buyNowNote(price: 51_500, locale: us) == "This ends the auction and you buy the car for $51,500. Fees and transport are extra.")
    }

    @Test func sendingTitleFollowsTheRequest() {
        #expect(BidCopy.sendingTitle(for: .bid(amount: 1), fallback: "x") == "Placing bid…")
        #expect(BidCopy.sendingTitle(for: .buyNow, fallback: "x") == "Buying…")
        #expect(BidCopy.sendingTitle(for: nil, fallback: "x") == "x")
    }

    @Test func rangeExplanationNamesTheMinimumAndTheTop() throws {
        let state = bidTestState(try bidTestVehicle(current: 34_000, buyNow: 51_500))
        let limits = try #require(BidAmounts.limits(for: state))
        let text = BidCopy.rangeExplanation(for: limits, state: state, locale: us)
        #expect(text.contains("The minimum is $34,100, one $100 step above the current bid of $34,000."))
        #expect(text.contains("The most you can bid is $51,400."))
        #expect(text.contains("$51,500 or more, use Buy now."))
    }

    @Test func rangeExplanationWithoutBidsOrBuyNow() throws {
        let state = bidTestState(try bidTestVehicle(current: nil, startingBid: 10_000, buyNow: nil))
        let limits = try #require(BidAmounts.limits(for: state))
        let text = BidCopy.rangeExplanation(for: limits, state: state, locale: us)
        #expect(text.contains("The minimum is $10,000, the starting bid."))
        #expect(text.contains("There's no maximum on this car."))
    }

    @Test func unavailableReasonsInPriorityOrder() throws {
        let vehicle = try bidTestVehicle()
        let open = bidTestState(vehicle)
        #expect(BidCopy.bidUnavailableReason(state: open, isOnline: true) == nil)
        #expect(BidCopy.bidUnavailableReason(state: open, isOnline: false) == "Bidding is paused while you're offline.")
        #expect(BidCopy.bidUnavailableReason(state: bidTestState(vehicle, at: Date(timeIntervalSince1970: 0)), isOnline: true) == "This auction hasn't opened yet.")
        #expect(BidCopy.bidUnavailableReason(state: bidTestState(vehicle, at: Date(timeIntervalSince1970: 1_900_000_000)), isOnline: false) == "This auction has ended. Bids can't be placed.")
        let leading = bidTestState(vehicle, actions: [.bid(vehicleID: vehicle.id, amount: 20_100, at: open.window.startsAt.addingTimeInterval(3600))], at: open.window.startsAt.addingTimeInterval(3700))
        #expect(BidCopy.bidUnavailableReason(state: leading, isOnline: true) == "You're already the high bidder.")
        let capped = bidTestState(try bidTestVehicle(current: 49_900, buyNow: 50_000))
        #expect(BidCopy.bidUnavailableReason(state: capped, isOnline: true) == "Bids can't go higher. Use Buy now.")
    }

    @Test func buyNowUnavailableReasons() throws {
        let open = bidTestState(try bidTestVehicle())
        #expect(BidCopy.buyNowUnavailableReason(state: open, isOnline: true) == nil)
        #expect(BidCopy.buyNowUnavailableReason(state: open, isOnline: false) == "Buying is paused while you're offline.")
        let noPrice = bidTestState(try bidTestVehicle(buyNow: nil))
        #expect(BidCopy.buyNowUnavailableReason(state: noPrice, isOnline: true) == "Buy now isn't available any more.")
    }

    // MARK: Failure plans

    private func plan(_ error: AuctionServiceError, request: BidRequest = .bid(amount: 20_100), lot: LotState? = nil) throws -> BidFailurePlan {
        BidFailurePlan.make(for: error, request: request, lot: try lot ?? bidTestState(try bidTestVehicle()))
    }

    @Test func networkFailuresOfferTryAgain() throws {
        for error in [AuctionServiceError.offline, .timedOut, .serverUnavailable, .couldNotSave] {
            #expect(try plan(error).action == .tryAgain)
        }
        #expect(try plan(.timedOut).message == "Couldn't reach the auction. Your bid wasn't placed.")
        #expect(try plan(.offline, request: .buyNow).message == "You're offline. Your purchase wasn't placed.")
    }

    @Test func outbidWhileSendingStaysOnTheSheetWithTheNewMinimum() throws {
        let result = try plan(.bidRejected(.belowMinimum(minimum: 20_200)))
        #expect(result.action == .stay)
        #expect(result.message.hasPrefix("Another bidder got there first. The new minimum is"))
        #expect(result.message.contains("20,200"))
        #expect(result.message.hasSuffix("Your bid wasn't placed."))
        #expect(try plan(.bidRejected(.notAStep)).action == .stay)
    }

    @Test func aboveTheMaximumStaysOnlyWhileABidIsStillPossible() throws {
        #expect(try plan(.bidRejected(.atOrAboveBuyNow)).action == .stay)
        let capped = bidTestState(try bidTestVehicle(current: 49_900, buyNow: 50_000))
        #expect(try plan(.bidRejected(.atOrAboveBuyNow), lot: capped).action == .close)
    }

    @Test func endedAndOtherDeadEndsClose() throws {
        #expect(try plan(.bidRejected(.ended)).action == .close)
        #expect(try plan(.bidRejected(.ended)).message == "The auction ended before your bid arrived. Your bid wasn't placed.")
        #expect(try plan(.bidRejected(.notOpenYet)).action == .close)
        #expect(try plan(.bidRejected(.alreadyLeading)).action == .close)
        #expect(try plan(.bidRejected(.alreadyBought)).action == .close)
        #expect(try plan(.unknownVehicle).action == .close)
        #expect(try plan(.auctionsRestarted).action == .close)
        #expect(try plan(.auctionsRestarted).message == "The auctions restarted. Your bid wasn't placed.")
    }

    @Test func everyBuyNowRejectionCloses() throws {
        let reasons: [BuyNowValidation] = [.notOpenYet, .ended, .alreadyBought, .noBuyNowPrice, .bidReachedBuyNow]
        for reason in reasons {
            #expect(try plan(.buyNowRejected(reason), request: .buyNow).action == .close)
        }
        #expect(try plan(.buyNowRejected(.bidReachedBuyNow), request: .buyNow).message
            == "The price reached the Buy now price, so Buy now is no longer available. Your purchase wasn't made.")
    }

    @Test func aRequestAlreadyOutStaysWithoutRetry() throws {
        #expect(try plan(.requestInProgress).action == .stay)
    }

    // MARK: Banners

    @Test func aWinningBidBannerNamesTheAmount() throws {
        let vehicle = try bidTestVehicle()
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let action = BuyerAction.bid(vehicleID: vehicle.id, amount: 20_100, at: at)
        let lot = bidTestState(vehicle, actions: [action], at: at.addingTimeInterval(1))
        let banner = BidCopy.successBanner(for: BidReceipt(action: action, lot: lot), request: .bid(amount: 20_100), locale: us)
        #expect(banner.kind == .success)
        #expect(banner.message == "Bid placed. You're winning at $20,100.")
        #expect(banner.bidAmount == 20_100)
        #expect(!banner.isStale(for: lot))
    }

    @Test func theBannerGoesStaleOnceTheBuyerIsOutbid() throws {
        let vehicle = try bidTestVehicle()
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let action = BuyerAction.bid(vehicleID: vehicle.id, amount: 20_100, at: at)
        let winning = bidTestState(vehicle, actions: [action], at: at.addingTimeInterval(1))
        let banner = BidCopy.successBanner(for: BidReceipt(action: action, lot: winning), request: .bid(amount: 20_100), locale: us)
        #expect(banner.isStale(for: bidTestState(vehicle)))
    }

    @Test func theBannerGoesStaleWhenTheAuctionEnds() throws {
        let vehicle = try bidTestVehicle()
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let action = BuyerAction.bid(vehicleID: vehicle.id, amount: 20_100, at: at)
        let winning = bidTestState(vehicle, actions: [action], at: at.addingTimeInterval(1))
        let banner = BidCopy.successBanner(for: BidReceipt(action: action, lot: winning), request: .bid(amount: 20_100), locale: us)
        let ended = bidTestState(vehicle, actions: [action], at: winning.window.endsAt.addingTimeInterval(1))
        #expect(banner.isStale(for: ended))
    }

    @Test func aBuyNowBannerSaysTheAuctionIsClosed() throws {
        let vehicle = try bidTestVehicle(buyNow: 50_000)
        let at = bidTestState(vehicle).window.startsAt.addingTimeInterval(3600)
        let action = BuyerAction.buyNow(vehicleID: vehicle.id, at: at)
        let lot = bidTestState(vehicle, actions: [action], at: at.addingTimeInterval(1))
        let banner = BidCopy.successBanner(for: BidReceipt(action: action, lot: lot), request: .buyNow, locale: us)
        #expect(banner.message == "You bought it for $50,000. The auction is closed.")
        #expect(!banner.isStale(for: bidTestState(vehicle)))
    }

    @Test func noCopyUsesDashes() {
        let samples = [BidCopy.bindingNote, BidCopy.sendingBid, BidCopy.offlineReason, BidCopy.amountChanged(to: 20_100, locale: us)]
        for text in samples { #expect(!text.contains("—") && !text.contains("–")) }
    }
}
