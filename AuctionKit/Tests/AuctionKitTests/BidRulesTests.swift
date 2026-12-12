import Foundation
import Testing
@testable import AuctionKit

struct BidRulesTests {
    // A-0004: starting 26,500, current 34,000 (9 bids), reserve 41,000, buy now 51,500.
    let ram: Vehicle
    // A-0011: starting 15,000, no bids, no reserve, no buy now.
    let noBids: Vehicle

    init() throws {
        ram = try Fixture.realVehicle(lot: "A-0004")
        noBids = try Fixture.realVehicle(lot: "A-0011")
    }

    @Test func incrementIsAFlat100() {
        #expect(BidRules.increment == 100)
    }

    @Test func minimumWithExistingBidsIsCurrentPlusOneStep() {
        #expect(Fixture.state(ram).minimumNextBid == 34_100)
        #expect(BidRules.minimumNextBid(currentBid: 34_000, startingBid: 26_500) == 34_100)
    }

    @Test func minimumWithNoBidsIsTheStartingBid() {
        #expect(Fixture.state(noBids).minimumNextBid == 15_000)
        #expect(BidRules.minimumNextBid(currentBid: nil, startingBid: 15_000) == 15_000)
    }

    @Test func acceptsTheMinimumAndWholeStepsAboveIt() {
        let state = Fixture.state(ram)
        #expect(BidRules.validate(amount: 34_100, state: state, now: Fixture.live) == .ok)
        #expect(BidRules.validate(amount: 35_100, state: state, now: Fixture.live) == .ok)
        #expect(BidRules.validate(amount: 15_000, state: Fixture.state(noBids), now: Fixture.live) == .ok)
    }

    @Test func cantBidAtOrBelowTheCurrentBid() {
        let state = Fixture.state(ram)
        #expect(BidRules.validate(amount: 34_000, state: state, now: Fixture.live) == .belowMinimum(minimum: 34_100))
        #expect(BidRules.validate(amount: 30_000, state: state, now: Fixture.live) == .belowMinimum(minimum: 34_100))
    }

    @Test func cantBidBelowTheStartingBid() {
        let state = Fixture.state(noBids)
        #expect(BidRules.validate(amount: 14_900, state: state, now: Fixture.live) == .belowMinimum(minimum: 15_000))
    }

    @Test func offStepAmountsAreRejected() {
        let state = Fixture.state(ram)
        #expect(BidRules.validate(amount: 34_150, state: state, now: Fixture.live) == .notAStep)
        #expect(BidRules.validate(amount: 34_101, state: state, now: Fixture.live) == .notAStep)
    }

    @Test func cantBidOnAnUpcomingLot() {
        let state = Fixture.state(ram, now: Fixture.beforeStart)
        #expect(BidRules.validate(amount: 34_100, state: state, now: Fixture.beforeStart) == .notOpenYet)
    }

    @Test func cantBidOnAnEndedLot() {
        let state = Fixture.state(ram, now: Fixture.afterEnd)
        #expect(BidRules.validate(amount: 34_100, state: state, now: Fixture.afterEnd) == .ended)
    }

    @Test func auctionEndingWhileTheSheetIsOpenRejectsTheBid() {
        let openedWhileLive = Fixture.state(ram, now: Fixture.window.endsAt.addingTimeInterval(-10))
        #expect(BidRules.validate(amount: 34_100, state: openedWhileLive, now: Fixture.window.endsAt) == .ended)
    }

    @Test func cantBidWhileAlreadyLeading() {
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.live)])
        #expect(state.leader == .buyer)
        #expect(BidRules.validate(amount: 34_200, state: state, now: Fixture.live) == .alreadyLeading)
    }

    @Test func maxBidIsOneStepUnderBuyNow() {
        let state = Fixture.state(ram)
        #expect(BidRules.validate(amount: 51_400, state: state, now: Fixture.live) == .ok)
        #expect(BidRules.validate(amount: 51_500, state: state, now: Fixture.live) == .atOrAboveBuyNow)
        #expect(BidRules.validate(amount: 60_000, state: state, now: Fixture.live) == .atOrAboveBuyNow)
    }

    @Test func oneStepUnderBuyNowLeavesOnlyBuyNow() {
        let lot = Fixture.vehicle(currentBid: 19_900, bidCount: 4, buyNow: 20_000)
        let state = Fixture.state(lot)
        #expect(state.minimumNextBid == 20_000)
        #expect(BidRules.validate(amount: 20_000, state: state, now: Fixture.live) == .atOrAboveBuyNow)
        #expect(state.buyNowAvailable)
        #expect(BidRules.validateBuyNow(state: state, now: Fixture.live) == .ok)
    }

    @Test func cantBidAfterBuyNow() {
        let state = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)])
        #expect(BidRules.validate(amount: 52_000, state: state, now: Fixture.live) == .alreadyBought)
        #expect(BidRules.validate(amount: 52_000, state: state, now: Fixture.afterEnd) == .alreadyBought)
    }

    @Test func checksRunInAFixedOrder() {
        // Timing wins over the amount: an upcoming lot says not open yet, even for a bad amount.
        let upcoming = Fixture.state(ram, now: Fixture.beforeStart)
        #expect(BidRules.validate(amount: 1, state: upcoming, now: Fixture.beforeStart) == .notOpenYet)
        // Leading wins over the amount.
        let leading = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.live)])
        #expect(BidRules.validate(amount: 1, state: leading, now: Fixture.live) == .alreadyLeading)
        // Buy now cap wins over off-step.
        #expect(BidRules.validate(amount: 51_550, state: Fixture.state(ram), now: Fixture.live) == .atOrAboveBuyNow)
    }

    // MARK: Buy now

    @Test func buyNowIsAllowedOnlyWhileLive() {
        #expect(BidRules.validateBuyNow(state: Fixture.state(ram), now: Fixture.live) == .ok)
        let upcoming = Fixture.state(ram, now: Fixture.beforeStart)
        #expect(BidRules.validateBuyNow(state: upcoming, now: Fixture.beforeStart) == .notOpenYet)
        let ended = Fixture.state(ram, now: Fixture.afterEnd)
        #expect(BidRules.validateBuyNow(state: ended, now: Fixture.afterEnd) == .ended)
    }

    @Test func buyNowNeedsABuyNowPrice() {
        #expect(BidRules.validateBuyNow(state: Fixture.state(noBids), now: Fixture.live) == .noBuyNowPrice)
    }

    @Test func buyNowIsGoneOnceTheBidReachesIt() {
        let lot = Fixture.vehicle(currentBid: 20_000, bidCount: 6, buyNow: 20_000)
        let state = Fixture.state(lot)
        #expect(!state.buyNowAvailable)
        #expect(BidRules.validateBuyNow(state: state, now: Fixture.live) == .bidReachedBuyNow)
        // With buy now gone, normal bidding carries on above it.
        #expect(BidRules.validate(amount: 20_100, state: state, now: Fixture.live) == .ok)
    }

    @Test func cantBuyNowTwice() {
        let state = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)])
        #expect(BidRules.validateBuyNow(state: state, now: Fixture.live) == .alreadyBought)
    }
}
