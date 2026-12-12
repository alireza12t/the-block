import Foundation
import Testing
@testable import AuctionKit

struct LotStateTests {
    // A-0004: starting 26,500, current 34,000 (9 bids), reserve 41,000, buy now 51,500.
    let ram: Vehicle
    // A-0001: current 21,000 (11 bids), reserve 29,000, no buy now.
    let mazda: Vehicle
    // A-0002: current 12,500 (13 bids), no reserve, no buy now.
    let noReserve: Vehicle
    // A-0011: starting 15,000, no bids, no reserve, no buy now.
    let noBids: Vehicle

    init() throws {
        ram = try Fixture.realVehicle(lot: "A-0004")
        mazda = try Fixture.realVehicle(lot: "A-0001")
        noReserve = try Fixture.realVehicle(lot: "A-0002")
        noBids = try Fixture.realVehicle(lot: "A-0011")
    }

    // MARK: Seed data and phase

    @Test func liveLotStartsFromTheSeedData() {
        let state = Fixture.state(ram)
        #expect(state.phase == .live(endsAt: Fixture.window.endsAt, endingSoon: false))
        #expect(state.currentBid == 34_000)
        #expect(state.bidCount == 9)
        #expect(state.leader == .otherDealer)
        #expect(state.reserveStatus == .notMet)
        #expect(state.buyNowAvailable)
        #expect(!state.hasBuyerBid)
        #expect(state.outcome == nil)
    }

    @Test func noBidLotHasNoLeader() {
        let state = Fixture.state(noBids)
        #expect(state.currentBid == nil)
        #expect(state.bidCount == 0)
        #expect(state.leader == .nobody)
    }

    @Test func upcomingLotShowsSeedBidsAsPreBids() {
        let state = Fixture.state(ram, now: Fixture.beforeStart)
        #expect(state.phase == .upcoming(startsAt: Fixture.start))
        #expect(state.currentBid == 34_000)
        #expect(state.bidCount == 9)
        #expect(state.leader == .otherDealer)
        #expect(!state.buyNowAvailable)
    }

    @Test func bidsAndBuyNowBeforeTheStartAreIgnored() {
        let early = Fixture.beforeStart.addingTimeInterval(-10)
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: early), Fixture.buyNow(ram, at: early)])
        #expect(state.currentBid == 34_000)
        #expect(!state.isBought)
    }

    @Test func bidExactlyAtTheStartIsAccepted() {
        let atStart = Fixture.state(ram, now: Fixture.start)
        #expect(BidRules.validate(amount: 34_100, state: atStart, now: Fixture.start) == .ok)
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.start)], now: Fixture.start)
        #expect(state.currentBid == 34_100)
        #expect(state.leader == .buyer)
    }

    @Test func endingSoonInTheLastFiveMinutes() {
        let now = Fixture.window.endsAt.addingTimeInterval(-60)
        #expect(Fixture.state(ram, now: now).phase == .live(endsAt: Fixture.window.endsAt, endingSoon: true))
    }

    // MARK: Buyer bids

    @Test func buyerBidUpdatesTheLot() {
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_500, at: Fixture.live)])
        #expect(state.currentBid == 34_500)
        #expect(state.bidCount == 10)
        #expect(state.leader == .buyer)
        #expect(state.buyerHighestBid == 34_500)
        #expect(state.minimumNextBid == 34_600)
    }

    @Test func invalidActionsInTheLedgerAreSkipped() {
        let t = Fixture.live
        let actions = [
            Fixture.bid(ram, 34_000, at: t),                          // below minimum
            Fixture.bid(ram, 34_150, at: t.addingTimeInterval(1)),    // off step
            Fixture.bid(ram, 51_500, at: t.addingTimeInterval(2)),    // at buy now
            Fixture.bid(ram, 34_100, at: Fixture.afterEnd),           // after the end
        ]
        let state = Fixture.state(ram, actions, now: Fixture.afterEnd.addingTimeInterval(10))
        #expect(state.currentBid == 34_000)
        #expect(state.bidCount == 9)
        #expect(!state.hasBuyerBid)
    }

    @Test func actionsAfterNowAndForOtherLotsAreIgnored() {
        let later = Fixture.live.addingTimeInterval(60)
        let actions = [
            Fixture.bid(ram, 34_100, at: later),
            BuyerAction.bid(vehicleID: "someone-else", amount: 34_100, at: Fixture.live),
        ]
        let state = Fixture.state(ram, actions, now: Fixture.live)
        #expect(state.currentBid == 34_000)
        #expect(Fixture.state(ram, actions, now: later).currentBid == 34_100)
    }

    // MARK: Reserve

    @Test func reserveNotMetBelowIt() {
        #expect(Fixture.state(mazda).reserveStatus == .notMet)
        #expect(Fixture.state(mazda, [Fixture.bid(mazda, 28_900, at: Fixture.live)]).reserveStatus == .notMet)
    }

    @Test func reserveMetAtIt() {
        let state = Fixture.state(mazda, [Fixture.bid(mazda, 29_000, at: Fixture.live)])
        #expect(state.reserveStatus == .met)
    }

    @Test func reserveStatusWithNoReserve() {
        #expect(Fixture.state(noReserve).reserveStatus == .noReserve)
        #expect(Fixture.state(noBids).reserveStatus == .noReserve)
    }

    @Test func startingBidAloneNeverMeetsTheReserve() {
        let lot = Fixture.vehicle(startingBid: 10_000, reserve: 9_000)
        #expect(Fixture.state(lot).reserveStatus == .notMet)
    }

    // MARK: Buy now

    @Test func buyNowEndsTheLotWithTheBuyerAsWinner() {
        let state = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)], now: Fixture.live.addingTimeInterval(60))
        #expect(state.phase == .ended(.wonByBuyNow))
        #expect(state.outcome == .wonByBuyNow)
        #expect(state.isBought)
        #expect(state.leader == .buyer)
        #expect(state.currentBid == 51_500)
        #expect(state.bidCount == 9)
        #expect(!state.buyNowAvailable)
        #expect(state.buyNowPriceInPlay == nil)
    }

    @Test func buyerInvolvedCoversBidsAndBuyNow() {
        #expect(!Fixture.state(ram).buyerInvolved)
        #expect(Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.live)]).buyerInvolved)
        let bought = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)])
        #expect(bought.buyerInvolved)
        #expect(!bought.hasBuyerBid)
    }

    @Test func buyNowStaysTheOutcomeAfterTheWindowCloses() {
        let state = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)], now: Fixture.afterEnd)
        #expect(state.outcome == .wonByBuyNow)
    }

    @Test func actionsAfterBuyNowAreIgnored() {
        let t = Fixture.live
        let state = Fixture.state(ram, [
            Fixture.buyNow(ram, at: t),
            Fixture.bid(ram, 34_100, at: t.addingTimeInterval(1)),
            Fixture.buyNow(ram, at: t.addingTimeInterval(2)),
        ], now: t.addingTimeInterval(3))
        #expect(state.currentBid == 51_500)
        #expect(state.bidCount == 9)
        #expect(state.buyerHighestBid == nil)
    }

    @Test func buyNowHiddenOnceTheCurrentBidReachesIt() {
        let below = Fixture.state(Fixture.vehicle(currentBid: 19_900, bidCount: 3, buyNow: 20_000))
        #expect(below.buyNowAvailable)
        let at = Fixture.state(Fixture.vehicle(currentBid: 20_000, bidCount: 3, buyNow: 20_000))
        #expect(!at.buyNowAvailable)
        let above = Fixture.state(Fixture.vehicle(currentBid: 20_500, bidCount: 3, buyNow: 20_000))
        #expect(!above.buyNowAvailable)
        #expect(above.buyNowPrice == 20_000)
    }

    @Test func buyNowHiddenOnLotsWithoutAPrice() {
        #expect(!Fixture.state(noBids).buyNowAvailable)
    }

    // MARK: Ended outcomes

    @Test func wonWithNoReserve() {
        let state = Fixture.state(noBids, [Fixture.bid(noBids, 15_000, at: Fixture.live)], now: Fixture.afterEnd)
        #expect(state.outcome == .won)
        #expect(state.currentBid == 15_000)
    }

    @Test func wonWithReserveMet() {
        let state = Fixture.state(mazda, [Fixture.bid(mazda, 29_000, at: Fixture.live)], now: Fixture.afterEnd)
        #expect(state.outcome == .won)
    }

    @Test func wonByBuyNow() {
        let state = Fixture.state(ram, [Fixture.buyNow(ram, at: Fixture.live)], now: Fixture.afterEnd)
        #expect(state.outcome == .wonByBuyNow)
    }

    @Test func highBidderButReserveNotMet() {
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.live)], now: Fixture.afterEnd)
        #expect(state.outcome == .reserveNotMet)
        #expect(state.leader == .buyer)
    }

    @Test func lostToAHigherBid() {
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: Fixture.live)], rival: StepRival(), now: Fixture.afterEnd)
        #expect(state.outcome == .lostToHigherBid)
        #expect(state.currentBid == 34_200)
        #expect(state.buyerHighestBid == 34_100)
    }

    @Test func soldToAnotherDealer() {
        #expect(Fixture.state(noReserve, now: Fixture.afterEnd).outcome == .soldToOther)
        let reserveMet = Fixture.vehicle(currentBid: 12_000, bidCount: 5, reserve: 11_000)
        #expect(Fixture.state(reserveMet, now: Fixture.afterEnd).outcome == .soldToOther)
    }

    @Test func otherDealerHighButReserveNotMet() {
        #expect(Fixture.state(mazda, now: Fixture.afterEnd).outcome == .endedReserveNotMet)
    }

    @Test func endedWithNoBids() {
        #expect(Fixture.state(noBids, now: Fixture.afterEnd).outcome == .endedNoBids)
    }

    // MARK: Replay

    @Test func replayingTheSameActionsGivesTheSameState() {
        let t = Fixture.live
        let actions = [
            Fixture.bid(ram, 34_100, at: t),
            Fixture.bid(ram, 34_500, at: t.addingTimeInterval(30)),
            Fixture.buyNow(ram, at: t.addingTimeInterval(60)),
        ]
        let first = Fixture.state(ram, actions, rival: StepRival(), now: Fixture.afterEnd)
        let second = Fixture.state(ram, actions, rival: StepRival(), now: Fixture.afterEnd)
        #expect(first == second)
    }

    @Test func actionsOutOfOrderAreReplayedByTime() {
        let t = Fixture.live
        let inOrder = [
            Fixture.bid(ram, 34_100, at: t),                         // rival answers 34,200 at t+5
            Fixture.bid(ram, 34_300, at: t.addingTimeInterval(60)),  // rival answers 34,400 at t+65
            Fixture.bid(ram, 34_500, at: t.addingTimeInterval(120)), // rival answers 34,600 at t+125
        ]
        let now = t.addingTimeInterval(121)
        let expected = Fixture.state(ram, inOrder, rival: StepRival(), now: now)
        #expect(expected.currentBid == 34_500)
        #expect(expected.bidCount == 9 + 5)
        #expect(expected.leader == .buyer)
        #expect(Fixture.state(ram, inOrder.reversed(), rival: StepRival(), now: now) == expected)
        #expect(Fixture.state(ram, [inOrder[1], inOrder[2], inOrder[0]], rival: StepRival(), now: now) == expected)
    }

    @Test func sameTimeActionsReplayTheSameWayInAnyOrder() {
        let t = Fixture.live
        let a = [Fixture.bid(ram, 34_100, at: t), Fixture.bid(ram, 34_500, at: t), Fixture.buyNow(ram, at: t)]
        let expected = Fixture.state(ram, a)
        #expect(Fixture.state(ram, a.reversed()) == expected)
        #expect(Fixture.state(ram, [a[1], a[2], a[0]]) == expected)
        // Bids sort before buy now at the same moment, lowest first.
        #expect(expected.buyerHighestBid == 34_100)
        #expect(expected.isBought)
    }

    // MARK: Rival hook

    @Test func rivalReplyWaitsForItsTime() {
        let t = Fixture.live
        let bid = [Fixture.bid(ram, 34_100, at: t)]
        #expect(Fixture.state(ram, bid, rival: StepRival(), now: t.addingTimeInterval(4)).leader == .buyer)
        let answered = Fixture.state(ram, bid, rival: StepRival(), now: t.addingTimeInterval(5))
        #expect(answered.leader == .otherDealer)
        #expect(answered.currentBid == 34_200)
        #expect(answered.bidCount == 11)
    }

    @Test func rivalReplyAfterTheEndIsDropped() {
        let bidAt = Fixture.window.endsAt.addingTimeInterval(-3)
        let state = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: bidAt)], rival: StepRival(), now: Fixture.afterEnd.addingTimeInterval(60))
        #expect(state.leader == .buyer)
        #expect(state.outcome == .reserveNotMet)
    }

    @Test func rivalReplyAfterBuyNowIsDropped() {
        let t = Fixture.live
        let state = Fixture.state(ram, [
            Fixture.bid(ram, 34_100, at: t),
            Fixture.buyNow(ram, at: t.addingTimeInterval(2)),
        ], rival: StepRival(), now: t.addingTimeInterval(60))
        #expect(state.outcome == .wonByBuyNow)
        #expect(state.currentBid == 51_500)
    }

    @Test func rivalFollowsTheSameAmountRules() {
        let t = Fixture.live
        // Reaching the buy now price is not allowed for the rival either.
        let atBuyNow = Fixture.state(ram, [Fixture.bid(ram, 51_400, at: t)], rival: StepRival(), now: t.addingTimeInterval(10))
        #expect(atBuyNow.leader == .buyer)
        // Off-step replies are dropped.
        let offStep = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: t)], rival: StepRival(step: 50), now: t.addingTimeInterval(10))
        #expect(offStep.leader == .buyer)
    }

    @Test func bidAtTheExactInstantOfARivalReplySurvivesReplay() {
        let lot = Fixture.vehicle(currentBid: 20_000, bidCount: 3)
        let t = Fixture.live
        let first = Fixture.bid(lot, 20_100, at: t)
        let replyAt = t.addingTimeInterval(5)
        // At replyAt the store sees the rival leading at 20,200 and accepts 20,300.
        let seen = Fixture.state(lot, [first], rival: StepRival(), now: replyAt)
        #expect(seen.leader == .otherDealer)
        #expect(BidRules.validate(amount: 20_300, state: seen, now: replyAt) == .ok)
        // After a relaunch the same bid must still be there.
        let replayed = Fixture.state(lot, [first, Fixture.bid(lot, 20_300, at: replyAt)], rival: StepRival(), now: replyAt.addingTimeInterval(1))
        #expect(replayed.buyerHighestBid == 20_300)
        #expect(replayed.currentBid == 20_300)
        #expect(replayed.leader == .buyer)
        #expect(replayed.bidCount == 3 + 3)
    }

    @Test func buyerCanBidAgainAfterBeingOutbid() {
        let t = Fixture.live
        let outbid = Fixture.state(ram, [Fixture.bid(ram, 34_100, at: t)], rival: StepRival(), now: t.addingTimeInterval(10))
        #expect(BidRules.validate(amount: 34_300, state: outbid, now: t.addingTimeInterval(10)) == .ok)
    }
}
