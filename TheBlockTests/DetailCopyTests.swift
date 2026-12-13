import AuctionKit
import Foundation
import Testing
@testable import TheBlock

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private let window = AuctionWindow(startsAt: start, endsAt: start.addingTimeInterval(24 * 3600))
private let live = start.addingTimeInterval(3600)

private func vehicle(reserve: Int? = 30_000, buyNow: Int? = 50_000, current: Int? = 20_000, bids: Int = 4) throws -> Vehicle {
    func number(_ value: Int?) -> String { value.map(String.init) ?? "null" }
    let json = """
    {"id":"v1","vin":"VIN123","year":2023,"make":"Ram","model":"1500","trim":"Laramie","body_style":"truck",
     "exterior_color":"Green","interior_color":"White","engine":"V8","transmission":"CVT","drivetrain":"4WD",
     "odometer_km":58993,"fuel_type":"Gasoline","condition_grade":3.8,"condition_report":"Fair.","damage_notes":[],
     "title_status":"clean","province":"British Columbia","city":"Surrey","auction_start":"2026-04-03T12:00:00",
     "starting_bid":10000,"reserve_price":\(number(reserve)),"buy_now_price":\(number(buyNow)),"images":["https://placehold.co/600x400"],
     "selling_dealership":"Fraser Valley Auto Group","lot":"A-0004","current_bid":\(number(current)),"bid_count":\(bids)}
    """
    return try JSONDecoder().decode(Vehicle.self, from: Data(json.utf8))
}

private func state(_ vehicle: Vehicle, actions: [BuyerAction] = [], at now: Date = live) -> LotState {
    LotState.derive(vehicle: vehicle, window: window, actions: actions, now: now)
}

@Suite("Detail copy")
struct DetailCopyTests {
    @Test func countdownFormats() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(DetailCopy.remaining(until: now.addingTimeInterval(40), now: now) == "40s")
        #expect(DetailCopy.remaining(until: now.addingTimeInterval(12 * 60 + 40), now: now) == "12m 40s")
        #expect(DetailCopy.remaining(until: now.addingTimeInterval(2 * 3600 + 30 * 60 + 5), now: now) == "2h 30m")
        #expect(DetailCopy.remaining(until: now.addingTimeInterval(86_400 + 4 * 3600), now: now) == "1d 4h")
        #expect(DetailCopy.remaining(until: now.addingTimeInterval(-5), now: now) == "0s")
    }

    @Test func spokenCountdownNeverNamesSeconds() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(DetailCopy.spokenRemaining(until: now.addingTimeInterval(12 * 60 + 40), now: now) == "12 minutes")
        #expect(DetailCopy.spokenRemaining(until: now.addingTimeInterval(61), now: now) == "1 minute")
        #expect(DetailCopy.spokenRemaining(until: now.addingTimeInterval(30), now: now) == "less than a minute")
        #expect(DetailCopy.spokenRemaining(until: now.addingTimeInterval(3600 + 60), now: now) == "1 hour 1 minute")
    }

    @Test func reserveWordsMatchThePlan() {
        #expect(DetailCopy.reserve(.met, ended: false).headline == "Reserve met: this car will sell")
        #expect(DetailCopy.reserve(.notMet, ended: false).headline == "Reserve not met yet")
        #expect(DetailCopy.reserve(.noReserve, ended: false).headline == "No reserve")
        #expect(DetailCopy.reserve(.notMet, ended: true).headline == "Reserve not met")
    }

    @Test func titleKinds() {
        #expect(DetailCopy.TitleKind("clean").isWarning == false)
        #expect(DetailCopy.TitleKind("salvage").isWarning)
        #expect(DetailCopy.TitleKind("rebuilt").headline == "Rebuilt title")
        #expect(DetailCopy.TitleKind("Salvage").headline == "Salvage title")
    }

    @Test func sentenceCaseKeepsAcronyms() {
        #expect(DetailCopy.sentenceCase("sedan") == "Sedan")
        #expect(DetailCopy.sentenceCase("SUV") == "SUV")
        #expect(DetailCopy.sentenceCase("CVT") == "CVT")
        #expect(DetailCopy.sentenceCase("single-speed") == "Single-speed")
    }

    @Test func gradeSegments() {
        #expect(DetailCopy.filledSegments(3.8) == 4)
        #expect(DetailCopy.filledSegments(2.4) == 2)
        #expect(DetailCopy.filledSegments(5.0) == 5)
        #expect(DetailCopy.filledSegments(1.0) == 1)
    }

    @Test func subtitleUsesShortProvince() throws {
        let text = DetailCopy.subtitle(of: try vehicle(), locale: Locale(identifier: "en_CA"))
        #expect(text == "Truck · Green · 58,993 km · Surrey, BC")
        #expect(DetailCopy.place(of: try vehicle()) == "Surrey, British Columbia")
    }

    @Test func buyerPositionOnALiveLot() throws {
        let car = try vehicle()
        #expect(DetailCopy.liveStanding(for: state(car)) == nil)
        let winning = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        #expect(DetailCopy.liveStanding(for: winning)?.headline == "You're winning")
    }

    @Test func endedOutcomesInPlainWords() throws {
        let after = window.endsAt.addingTimeInterval(1)
        let car = try vehicle(reserve: nil, buyNow: nil)
        let won = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: after)
        let standing = DetailCopy.endedStanding(for: won, title: "2023 Ram", locale: Locale(identifier: "en_CA"))
        #expect(standing?.headline == "You won at $20,100")
        #expect(standing?.detail?.contains("No reserve, so the highest bid wins.") == true)

        let none = state(try vehicle(current: nil, bids: 0), at: after)
        #expect(DetailCopy.endedStanding(for: none, title: "x")?.headline == "Ended with no bids")

        let other = state(try vehicle(), at: after)
        #expect(DetailCopy.endedStanding(for: other, title: "x", locale: Locale(identifier: "en_CA"))?.headline == "Ended, reserve not met")

        let bought = state(try vehicle(), actions: [.buyNow(vehicleID: "v1", at: live)], at: after)
        #expect(DetailCopy.endedStanding(for: bought, title: "x", locale: Locale(identifier: "en_CA"))?.headline == "Bought for $50,000")
    }
}

@Suite("Detail copy, ended and upcoming")
struct DetailCopyEndedTests {
    private let after = window.endsAt.addingTimeInterval(1)
    private let en = Locale(identifier: "en_CA")

    @Test func reserveNotMetEndedSaysNotSoldUnlessSellerAccepts() throws {
        let car = try vehicle(current: 20_000)
        let mine = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: after)
        #expect(mine.outcome == .reserveNotMet)
        let standing = DetailCopy.endedStanding(for: mine, title: "x", locale: en)
        #expect(standing?.headline == "You were high bidder, reserve not met")
        #expect(standing?.detail == "Your $20,100 was the top bid. Not sold unless the seller accepts.")
    }

    @Test func lostToHigherBidBothReserveBranches() throws {
        let below = try vehicle(reserve: 90_000, current: 20_000)
        let rivalReply = RivalBid(amount: 20_200, at: live.addingTimeInterval(5))
        struct Rival: RivalBidding {
            let bid: RivalBid
            func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid? { bid }
        }
        let lostBelow = LotState.derive(
            vehicle: below, window: window, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)],
            rival: Rival(bid: rivalReply), now: after
        )
        #expect(lostBelow.outcome == .lostToHigherBid)
        #expect(DetailCopy.endedStanding(for: lostBelow, title: "x", locale: en)?.headline == "Another dealer outbid you")
        #expect(DetailCopy.endedStanding(for: lostBelow, title: "x", locale: en)?.detail?.contains("Not sold unless the seller accepts.") == true)

        let met = try vehicle(reserve: 20_150, current: 20_000)
        let lostMet = LotState.derive(
            vehicle: met, window: window, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)],
            rival: Rival(bid: rivalReply), now: after
        )
        #expect(lostMet.outcome == .lostToHigherBid)
        #expect(DetailCopy.endedStanding(for: lostMet, title: "x", locale: en)?.headline == "Sold to another buyer at $20,200")
    }

    @Test func soldToOtherAndEndedReserveNotMet() throws {
        let sold = state(try vehicle(reserve: 15_000), at: after)
        #expect(sold.outcome == .soldToOther)
        #expect(DetailCopy.endedStanding(for: sold, title: "x", locale: en)?.headline == "Sold to another buyer at $20,000")
        let unmet = state(try vehicle(reserve: 90_000), at: after)
        #expect(DetailCopy.endedStanding(for: unmet, title: "x", locale: en)?.detail?.contains("Not sold unless the seller accepts.") == true)
    }

    @Test func outbidTextOnALiveLot() throws {
        struct Rival: RivalBidding {
            func reply(toBuyerBid amount: Int, placedAt: Date, vehicle: Vehicle, window: AuctionWindow) -> RivalBid? {
                RivalBid(amount: amount + 100, at: placedAt.addingTimeInterval(5))
            }
        }
        let outbid = LotState.derive(
            vehicle: try vehicle(), window: window, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)],
            rival: Rival(), now: live.addingTimeInterval(60)
        )
        let standing = DetailCopy.liveStanding(for: outbid, locale: en)
        #expect(standing?.headline == "You've been outbid")
        #expect(standing?.detail == "Another dealer bid $20,200. Your bid was $20,100.")
    }

    @Test func upcomingPreBids() throws {
        let pre = state(try vehicle(bids: 3), at: start.addingTimeInterval(-3600))
        #expect(DetailCopy.priceLabel(for: pre) == "Highest pre-bid")
        #expect(DetailCopy.bidSummary(for: pre, locale: en) == "3 pre-bids · opened at $10,000")
        let none = state(try vehicle(current: nil, bids: 0), at: start.addingTimeInterval(-3600))
        #expect(DetailCopy.priceLabel(for: none) == "Starting bid")
        #expect(DetailCopy.bidSummary(for: none) == "No bids yet")
    }

    @Test func endedReserveLines() {
        #expect(DetailCopy.reserve(.met, ended: true).headline == "Reserve met")
        #expect(DetailCopy.reserve(.noReserve, ended: true).headline == "No reserve")
        #expect(DetailCopy.reserve(.notMet, ended: true).detail == "The seller's minimum price wasn't reached.")
    }

    @Test func buyNowWinLabel() throws {
        let bought = state(try vehicle(), actions: [.buyNow(vehicleID: "v1", at: live)], at: after)
        #expect(DetailCopy.priceLabel(for: bought) == "Bought for")
    }
}

@Suite("Bid bar model")
struct BidBarModelTests {
    @Test func liveWithBuyNow() throws {
        let model = BidBarModel.make(state: state(try vehicle()), isOnline: true, requestInFlight: false)
        #expect(model?.primary == .bid(20_100))
        #expect(model?.canBid == true)
        #expect(model?.buyNowPrice == 50_000)
        #expect(model?.canBuyNow == true)
        #expect(model?.reason == nil)
    }

    @Test func leadingHidesTheBidButtonAndKeepsBuyNow() throws {
        let car = try vehicle()
        let leading = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        let model = BidBarModel.make(state: leading, isOnline: true, requestInFlight: false)
        // Board B: the detail card says "You're winning", the bar keeps only Buy now.
        #expect(model?.showsBid == false)
        #expect(model?.canBid == false)
        #expect(model?.reason == nil)
        #expect(model?.canBuyNow == true)
    }

    @Test func leadingWithoutBuyNowLeavesTheBarEmptyBecausePageSaysWinning() throws {
        let car = try vehicle(buyNow: nil)
        let leading = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        let model = BidBarModel.make(state: leading, isOnline: true, requestInFlight: false)
        #expect(model?.showsBid == false)
        #expect(model?.buyNowPrice == nil)
        #expect(model?.reason == nil)
        #expect(DetailCopy.liveStanding(for: leading)?.headline == "You're winning")
    }

    @Test func offlineWhileLeadingStillSaysSo() throws {
        let car = try vehicle(buyNow: nil)
        let leading = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        let model = BidBarModel.make(state: leading, isOnline: false, requestInFlight: false)
        #expect(model?.reason == "Bidding is paused while you're offline.")
        #expect(model?.showsBid == false)
    }

    @Test func theReasonIsNotAnnouncedWhileTheSheetIsSending() throws {
        let car = try vehicle()
        #expect(BidBarModel.make(state: state(car), isOnline: false, requestInFlight: false)?.announcesReason == true)
        #expect(BidBarModel.make(state: state(car), isOnline: true, requestInFlight: true)?.announcesReason == false)
    }

    @Test func whileASheetIsSendingTheBarDoesNotAnnounceWinningEvenAfterTheBidLanded() throws {
        let car = try vehicle()
        let leading = state(car, actions: [.bid(vehicleID: "v1", amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        // The store is done, but the sheet is still holding "Placing bid…": the view counts that as in flight.
        let model = BidBarModel.make(state: leading, isOnline: true, requestInFlight: true)
        #expect(model?.announcesReason == false)
        #expect(model?.reason == "Your last request is still sending. Please wait.")
    }

    @Test func offlinePausesEverything() throws {
        let model = BidBarModel.make(state: state(try vehicle()), isOnline: false, requestInFlight: false)
        #expect(model?.canBid == false)
        #expect(model?.canBuyNow == false)
        #expect(model?.reason == "Bidding is paused while you're offline.")
    }

    @Test func requestInFlightPausesEverything() throws {
        let model = BidBarModel.make(state: state(try vehicle()), isOnline: true, requestInFlight: true)
        #expect(model?.canBid == false)
        #expect(model?.canBuyNow == false)
        #expect(model?.reason != nil)
    }

    @Test func upcomingShowsOpensInAndNoBuyNow() throws {
        let model = BidBarModel.make(state: state(try vehicle(), at: start.addingTimeInterval(-3600)), isOnline: true, requestInFlight: false)
        #expect(model?.primary == .opensAt(start))
        #expect(model?.canBid == false)
        #expect(model?.buyNowPrice == nil)
    }

    @Test func endedHasNoBar() throws {
        #expect(BidBarModel.make(state: state(try vehicle(), at: window.endsAt.addingTimeInterval(1)), isOnline: true, requestInFlight: false) == nil)
    }

    @Test func bidCannotReachBuyNow() throws {
        let car = try vehicle(buyNow: 20_100, current: 20_000)
        let model = BidBarModel.make(state: state(car), isOnline: true, requestInFlight: false)
        #expect(model?.canBid == false)
        #expect(model?.reason == "Bids can't go higher. Use Buy now.")
        #expect(model?.canBuyNow == true)
    }
}
