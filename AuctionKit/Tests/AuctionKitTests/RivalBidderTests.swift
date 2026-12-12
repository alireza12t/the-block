import Foundation
import Testing
@testable import AuctionKit

// Expected values here were computed with a separate Python script that implements the same
// FNV-1a and SplitMix64 steps, not with this Swift code.

struct StableHashTests {
    // Published FNV-1a 64 test vectors.
    @Test func matchesPublishedVectors() {
        #expect(StableHash.fnv1a64("") == 0xcbf2_9ce4_8422_2325)
        #expect(StableHash.fnv1a64("a") == 0xaf63_dc4c_8601_ec8c)
        #expect(StableHash.fnv1a64("foobar") == 0x8594_4171_f739_67e8)
    }

    @Test func matchesRealLotIDs() {
        // A-0001 and A-0002.
        #expect(StableHash.fnv1a64("4e3cd74f-bb88-4efe-b234-bcb2f7474b40") == 0xc7b2_bf68_7492_d4b7)
        #expect(StableHash.fnv1a64("0d6607da-d827-4da6-bfbb-ecab5dbd77c5") == 0x7a2d_aa4e_7339_7b67)
    }

    @Test func continuingEqualsHashingTheWholeString() {
        let joined = StableHash.fnv1a64("lot-1|rival")
        let continued = StableHash.fnv1a64("|rival", continuing: StableHash.fnv1a64("lot-1"))
        #expect(joined == continued)
    }
}

struct RivalBidderTests {
    let vehicles: [Vehicle]
    // A-0001: current 21,000, reserve 29,000, no buy now. Has a rival, ceiling 31,600.
    let mazda: Vehicle
    // A-0002: current 12,500, no reserve, no buy now. No rival.
    let noRival: Vehicle
    // A-0004: current 34,000, reserve 41,000, buy now 51,500. Has a rival, ceiling 44,200 (from the reserve).
    let ram: Vehicle
    // A-0005: current 30,500, no reserve, buy now 33,500. Has a rival, ceiling 33,400 (capped by buy now).
    let cappedByBuyNow: Vehicle
    // A-0011: starting 15,000, no bids, no reserve, no buy now. Has a rival, ceiling 17,700.
    let noReserve: Vehicle

    let rival = RivalBidder()

    init() throws {
        vehicles = try VehicleLoader.loadBundled()
        mazda = try Fixture.realVehicle(lot: "A-0001")
        noRival = try Fixture.realVehicle(lot: "A-0002")
        ram = try Fixture.realVehicle(lot: "A-0004")
        cappedByBuyNow = try Fixture.realVehicle(lot: "A-0005")
        noReserve = try Fixture.realVehicle(lot: "A-0011")
    }

    private func reply(_ vehicle: Vehicle, _ amount: Int, at date: Date = Fixture.live) -> RivalBid? {
        rival.reply(toBuyerBid: amount, placedAt: date, vehicle: vehicle, window: Fixture.window)
    }

    // MARK: Which lots have a rival

    @Test func aboutHalfTheRealLotsHaveARival() {
        let count = vehicles.filter(RivalBidder.hasRival).count
        #expect((80...120).contains(count))
        // Exact count from the Python reference.
        #expect(count == 107)
    }

    @Test func knownLotsHaveTheExpectedRival() {
        #expect(RivalBidder.hasRival(mazda))
        #expect(RivalBidder.hasRival(ram))
        #expect(RivalBidder.hasRival(noReserve))
        #expect(!RivalBidder.hasRival(noRival))
        #expect(reply(noRival, 12_600) == nil)
    }

    @Test func turnedOffItNeverReplies() {
        let off = RivalBidder(isEnabled: false)
        for vehicle in vehicles {
            let amount = (vehicle.currentBid ?? vehicle.startingBid) + BidRules.increment
            #expect(off.reply(toBuyerBid: amount, placedAt: Fixture.live, vehicle: vehicle, window: Fixture.window) == nil)
        }
    }

    // MARK: Delay

    @Test func delayIsAlwaysFourToTenSeconds() {
        for vehicle in vehicles {
            let first = vehicle.currentBid ?? vehicle.startingBid
            for step in 0..<20 {
                let delay = RivalBidder.delay(for: vehicle, buyerBid: first + step * BidRules.increment)
                #expect(delay >= 4 && delay <= 10)
            }
        }
    }

    @Test func differentBidsGetDifferentDelays() {
        let delays = Set((0..<10).map { RivalBidder.delay(for: mazda, buyerBid: 21_100 + $0 * BidRules.increment) })
        #expect(delays.count > 5)
    }

    @Test func replyIsOneStepUpAfterTheDelay() throws {
        let bid = try #require(reply(mazda, 21_100))
        #expect(bid.amount == 21_200)
        #expect(bid.at == Fixture.live.addingTimeInterval(RivalBidder.delay(for: mazda, buyerBid: 21_100)))
    }

    /// Pins behavior across launches: the same lot and bid always get this exact reply.
    @Test func goldenReplyForARealLot() throws {
        #expect(RivalBidder.delay(for: mazda, buyerBid: 21_100) == 5.883)
        #expect(RivalBidder.delay(for: mazda, buyerBid: 21_300) == 7.629)
        #expect(RivalBidder.delay(for: ram, buyerBid: 34_100) == 8.306)
        let bid = try #require(reply(mazda, 21_100))
        #expect(bid == RivalBid(amount: 21_200, at: Fixture.live.addingTimeInterval(5.883)))
    }

    // MARK: Ceiling

    @Test func goldenCeilings() {
        #expect(RivalBidder.ceiling(for: mazda) == 31_600)
        #expect(RivalBidder.ceiling(for: ram) == 44_200)
        #expect(RivalBidder.ceiling(for: cappedByBuyNow) == 33_400)
        #expect(RivalBidder.ceiling(for: noReserve) == 17_700)
    }

    @Test func ceilingFollowsTheLotType() {
        for vehicle in vehicles {
            let ceiling = RivalBidder.ceiling(for: vehicle)
            #expect(ceiling % BidRules.increment == 0)
            let band: ClosedRange<Int>
            if let reserve = vehicle.reservePrice {
                band = (reserve * 105 / 100 / 100 * 100)...(reserve * 110 / 100)
            } else {
                let seed = vehicle.currentBid ?? vehicle.startingBid
                band = (seed * 110 / 100 / 100 * 100)...(seed * 120 / 100)
            }
            if let buyNow = vehicle.buyNowPrice {
                #expect(ceiling <= buyNow - BidRules.increment)
                #expect(band.contains(ceiling) || ceiling == buyNow - BidRules.increment)
            } else {
                #expect(band.contains(ceiling))
            }
        }
    }

    @Test func fortyFiveRealLotsHaveNeitherReserveNorBuyNow() {
        #expect(vehicles.filter { $0.reservePrice == nil && $0.buyNowPrice == nil }.count == 45)
    }

    @Test(arguments: [("A-0004", 44_200), ("A-0005", 33_400), ("A-0001", 31_600), ("A-0011", 17_700)])
    func repliesUpToTheCeilingAndNoFurther(lot: String, ceiling: Int) throws {
        let vehicle = try Fixture.realVehicle(lot: lot)
        #expect(reply(vehicle, ceiling - BidRules.increment)?.amount == ceiling)
        #expect(reply(vehicle, ceiling) == nil)
        #expect(reply(vehicle, ceiling + BidRules.increment) == nil)
    }

    @Test func neverRepliesAtOrAboveBuyNow() {
        for vehicle in vehicles where RivalBidder.hasRival(vehicle) {
            guard let buyNow = vehicle.buyNowPrice else { continue }
            var amount = vehicle.currentBid ?? vehicle.startingBid
            while amount < buyNow {
                if let bid = reply(vehicle, amount) { #expect(bid.amount < buyNow) }
                amount += BidRules.increment
            }
        }
    }

    // MARK: End of the auction

    @Test func noReplyInTheLastThirtySeconds() throws {
        let placedAt = Fixture.live
        let replyAt = placedAt.addingTimeInterval(RivalBidder.delay(for: mazda, buyerBid: 21_100))
        let inside = AuctionWindow(startsAt: Fixture.start, endsAt: replyAt.addingTimeInterval(29.999))
        let outside = AuctionWindow(startsAt: Fixture.start, endsAt: replyAt.addingTimeInterval(30.001))
        let afterEnd = AuctionWindow(startsAt: Fixture.start, endsAt: replyAt.addingTimeInterval(-1))
        #expect(rival.reply(toBuyerBid: 21_100, placedAt: placedAt, vehicle: mazda, window: inside) == nil)
        #expect(rival.reply(toBuyerBid: 21_100, placedAt: placedAt, vehicle: mazda, window: afterEnd) == nil)
        #expect(rival.reply(toBuyerBid: 21_100, placedAt: placedAt, vehicle: mazda, window: outside) != nil)
    }

    /// Whole-second times, so the boundary is exact: A-0004's reply to 35,800 comes exactly 8 s later.
    @Test func noReplyLandingExactlyThirtySecondsBeforeTheEnd() {
        let placedAt = Fixture.live
        #expect(RivalBidder.delay(for: ram, buyerBid: 35_800) == 8)
        let onBoundary = AuctionWindow(startsAt: Fixture.start, endsAt: placedAt.addingTimeInterval(38))
        let oneSecondEarlier = AuctionWindow(startsAt: Fixture.start, endsAt: placedAt.addingTimeInterval(39))
        #expect(rival.reply(toBuyerBid: 35_800, placedAt: placedAt, vehicle: ram, window: onBoundary) == nil)
        #expect(rival.reply(toBuyerBid: 35_800, placedAt: placedAt, vehicle: ram, window: oneSecondEarlier)
            == RivalBid(amount: 35_900, at: placedAt.addingTimeInterval(8)))
    }

    @Test func bidsInTheLastFortySecondsNeverGetALateReply() {
        let quietStart = Fixture.window.endsAt.addingTimeInterval(-RivalBidder.quietPeriod)
        for vehicle in vehicles where RivalBidder.hasRival(vehicle) {
            let amount = (vehicle.currentBid ?? vehicle.startingBid) + BidRules.increment
            for secondsLeft in stride(from: 40.0, through: 0.5, by: -0.5) {
                let placedAt = Fixture.window.endsAt.addingTimeInterval(-secondsLeft)
                if let bid = reply(vehicle, amount, at: placedAt) {
                    #expect(bid.at < quietStart)
                }
            }
        }
    }

    // MARK: With LotState.derive

    @Test func buyerIsOutbidAfterTheDelayAndNotBefore() {
        let actions = [Fixture.bid(mazda, 21_100, at: Fixture.live)]
        let replyAt = Fixture.live.addingTimeInterval(RivalBidder.delay(for: mazda, buyerBid: 21_100))

        let before = Fixture.state(mazda, actions, rival: rival, now: replyAt.addingTimeInterval(-0.001))
        #expect(before.leader == .buyer)
        #expect(before.currentBid == 21_100)
        #expect(before.bidCount == 12)

        let after = Fixture.state(mazda, actions, rival: rival, now: replyAt)
        #expect(after.leader == .otherDealer)
        #expect(after.currentBid == 21_200)
        #expect(after.bidCount == 13)
        #expect(after.buyerHighestBid == 21_100)
    }

    @Test func nextBuyerBidMustBeatTheRival() {
        let replyAt = Fixture.live.addingTimeInterval(RivalBidder.delay(for: mazda, buyerBid: 21_100))
        let nextAt = replyAt.addingTimeInterval(1)
        let first = Fixture.bid(mazda, 21_100, at: Fixture.live)

        let outbid = Fixture.state(mazda, [first], rival: rival, now: nextAt)
        #expect(BidRules.validate(amount: 21_200, state: outbid, now: nextAt) == .belowMinimum(minimum: 21_300))
        #expect(BidRules.validate(amount: 21_300, state: outbid, now: nextAt) == .ok)

        let tooLow = Fixture.state(mazda, [first, Fixture.bid(mazda, 21_200, at: nextAt)], rival: rival, now: nextAt)
        #expect(tooLow.leader == .otherDealer)
        #expect(tooLow.currentBid == 21_200)

        let beaten = Fixture.state(mazda, [first, Fixture.bid(mazda, 21_300, at: nextAt)], rival: rival, now: nextAt)
        #expect(beaten.leader == .buyer)
        #expect(beaten.currentBid == 21_300)
    }

    /// A buyer bid at the very instant of the rival's reply comes after it, so it must beat the rival.
    @Test func buyerBidAtTheReplyInstantMustBeatTheRival() {
        let replyAt = Fixture.live.addingTimeInterval(RivalBidder.delay(for: mazda, buyerBid: 21_100))
        let first = Fixture.bid(mazda, 21_100, at: Fixture.live)

        let tooLow = Fixture.state(mazda, [first, Fixture.bid(mazda, 21_200, at: replyAt)], rival: rival, now: replyAt)
        #expect(tooLow.leader == .otherDealer)
        #expect(tooLow.currentBid == 21_200)

        let beaten = Fixture.state(mazda, [first, Fixture.bid(mazda, 21_300, at: replyAt)], rival: rival, now: replyAt)
        #expect(beaten.leader == .buyer)
        #expect(beaten.currentBid == 21_300)
        #expect(beaten.bidCount == 14)
    }

    @Test func rivalStopsAtTheCeilingInAReplay() {
        let actions = biddingWar(on: noReserve, until: 18_000)
        let end = Fixture.state(noReserve, actions, rival: rival, now: Fixture.afterEnd)
        // The buyer's bid at the 17,700 ceiling gets no answer, so the buyer wins.
        #expect(end.leader == .buyer)
        #expect(end.currentBid == 17_700)
        #expect(end.outcome == .won)
    }

    @Test func rivalOnABuyNowLotStopsAtItsReserveBand() {
        let actions = biddingWar(on: ram, until: 51_400)
        let live = Fixture.state(ram, actions, rival: rival, now: Fixture.window.endsAt.addingTimeInterval(-60))
        // The rival stops at 44,200, well under buy now, so the buyer's 44,300 stands.
        #expect(live.leader == .buyer)
        #expect(live.currentBid == 44_300)
        #expect(live.buyNowAvailable)
    }

    @Test func rivalHoldsBelowBuyNowInAReplay() {
        let now = Fixture.window.endsAt.addingTimeInterval(-60)
        // Opening at 30,700 puts the rival on the even hundreds, so it can take the 33,400 step.
        let actions = biddingWar(on: cappedByBuyNow, from: 30_700, until: 33_400)
        let live = Fixture.state(cappedByBuyNow, actions, rival: rival, now: now)
        // The rival took the last step to 33,400. 33,500 is buy now, so the buyer can only Buy now.
        #expect(live.leader == .otherDealer)
        #expect(live.currentBid == 33_400)
        #expect(live.buyNowAvailable)
        #expect(BidRules.validate(amount: 33_500, state: live, now: now) == .atOrAboveBuyNow)
    }

    @Test func replayIsDeterministic() {
        let actions = biddingWar(on: mazda, until: 32_000)
        let now = Fixture.window.endsAt.addingTimeInterval(-60)
        let first = Fixture.state(mazda, actions, rival: RivalBidder(), now: now)
        let second = Fixture.state(mazda, actions.reversed(), rival: RivalBidder(), now: now)
        // A fixed permutation: every third action first, then the rest.
        let indices = actions.indices
        let permuted = indices.filter { $0 % 3 == 0 }.map { actions[$0] } + indices.filter { $0 % 3 != 0 }.map { actions[$0] }
        let third = Fixture.state(mazda, permuted, rival: RivalBidder(), now: now)
        #expect(first == second)
        #expect(first == third)
        // The rival's ceiling is 31,600, so the buyer's 31,700 stands.
        #expect(first.currentBid == 31_700)
        #expect(first.leader == .buyer)
    }

    /// The buyer opens at `opening` (default the minimum) and answers every rival reply one second
    /// later with the minimum, up to `limit`.
    /// Built by asking the rival directly, so it doesn't depend on `derive`.
    private func biddingWar(on vehicle: Vehicle, from opening: Int? = nil, until limit: Int) -> [BuyerAction] {
        var actions: [BuyerAction] = []
        var amount = opening ?? (vehicle.currentBid ?? vehicle.startingBid) + BidRules.increment
        var at = Fixture.live
        while amount <= limit {
            actions.append(Fixture.bid(vehicle, amount, at: at))
            guard let bid = reply(vehicle, amount, at: at) else { break }
            amount = bid.amount + BidRules.increment
            at = bid.at.addingTimeInterval(1)
        }
        return actions
    }
}
