import AuctionKit
import Foundation
import Testing
@testable import TheBlock

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private let window = AuctionWindow(startsAt: start, endsAt: start.addingTimeInterval(24 * 3600))
private let live = start.addingTimeInterval(3600)

func bidTestVehicle(current: Int? = 20_000, startingBid: Int = 10_000, buyNow: Int? = 50_000, title: String = "clean") throws -> Vehicle {
    func number(_ value: Int?) -> String { value.map(String.init) ?? "null" }
    let json = """
    {"id":"v1","vin":"VIN123","year":2023,"make":"Ram","model":"1500","trim":"Laramie","body_style":"truck",
     "exterior_color":"Green","interior_color":"White","engine":"V8","transmission":"CVT","drivetrain":"4WD",
     "odometer_km":58993,"fuel_type":"Gasoline","condition_grade":3.8,"condition_report":"Fair.","damage_notes":[],
     "title_status":"\(title)","province":"British Columbia","city":"Surrey","auction_start":"2026-04-03T12:00:00",
     "starting_bid":\(startingBid),"reserve_price":30000,"buy_now_price":\(number(buyNow)),"images":["https://placehold.co/600x400"],
     "selling_dealership":"Fraser Valley Auto Group","lot":"A-0004","current_bid":\(number(current)),"bid_count":4}
    """
    return try JSONDecoder().decode(Vehicle.self, from: Data(json.utf8))
}

func bidTestState(_ vehicle: Vehicle, actions: [BuyerAction] = [], at now: Date = live) -> LotState {
    LotState.derive(vehicle: vehicle, window: window, actions: actions, now: now)
}

@Suite("Bid amounts")
struct BidAmountsTests {
    @Test func limitsFollowTheCurrentBid() throws {
        let limits = try #require(BidAmounts.limits(for: bidTestState(try bidTestVehicle(current: 20_000, buyNow: nil))))
        #expect(limits == BidLimits(minimum: 20_100, maximum: nil))
    }

    @Test func noBidsStartsAtTheStartingBid() throws {
        let limits = try #require(BidAmounts.limits(for: bidTestState(try bidTestVehicle(current: nil, startingBid: 10_000, buyNow: nil))))
        #expect(limits.minimum == 10_000)
    }

    @Test func buyNowCapsTheTopOneStepBelowIt() throws {
        let limits = try #require(BidAmounts.limits(for: bidTestState(try bidTestVehicle(current: 20_000, buyNow: 50_000))))
        #expect(limits == BidLimits(minimum: 20_100, maximum: 49_900))
    }

    @Test func theTopStaysOnTheStepGridWhenBuyNowIsOffGrid() throws {
        // Minimum 20,100 and buy now 20,450: the rules take 20,100 and 20,200 ... 20,400. Top is 20,400.
        let state = bidTestState(try bidTestVehicle(current: 20_000, buyNow: 20_450))
        let limits = try #require(BidAmounts.limits(for: state))
        #expect(limits.maximum == 20_400)
        #expect(BidRules.validate(amount: 20_400, state: state, now: live) == .ok)
        #expect(BidRules.validate(amount: 20_500, state: state, now: live) == .atOrAboveBuyNow)
    }

    @Test func noBidRangeWhenTheMinimumReachesBuyNow() throws {
        #expect(BidAmounts.limits(for: bidTestState(try bidTestVehicle(current: 49_900, buyNow: 50_000))) == nil)
    }

    @Test func oneStepLeftMeansMinimumEqualsMaximum() throws {
        let limits = try #require(BidAmounts.limits(for: bidTestState(try bidTestVehicle(current: 49_800, buyNow: 50_000))))
        #expect(limits == BidLimits(minimum: 49_900, maximum: 49_900))
    }

    @Test func noLimitsWhileLeadingOrOutsideTheWindow() throws {
        let vehicle = try bidTestVehicle()
        let leading = bidTestState(vehicle, actions: [.bid(vehicleID: vehicle.id, amount: 20_100, at: live)], at: live.addingTimeInterval(1))
        #expect(leading.leader == .buyer)
        #expect(BidAmounts.limits(for: leading) == nil)
        #expect(BidAmounts.limits(for: bidTestState(vehicle, at: start.addingTimeInterval(-60))) == nil)
        #expect(BidAmounts.limits(for: bidTestState(vehicle, at: start.addingTimeInterval(25 * 3600))) == nil)
    }

    @Test func clampingRaisesToTheMinimumAndCutsToTheMaximum() {
        let limits = BidLimits(minimum: 20_100, maximum: 20_600)
        #expect(BidAmounts.clamp(0, to: limits) == 20_100)
        #expect(BidAmounts.clamp(20_100, to: limits) == 20_100)
        #expect(BidAmounts.clamp(20_300, to: limits) == 20_300)
        #expect(BidAmounts.clamp(99_000, to: limits) == 20_600)
    }

    @Test func clampingRoundsDownToAStepAboveTheMinimum() {
        let limits = BidLimits(minimum: 20_100, maximum: nil)
        #expect(BidAmounts.clamp(20_349, to: limits) == 20_300)
        #expect(BidAmounts.clamp(20_350, to: limits) == 20_300)
    }

    @Test func steppingMovesOneStepAndStopsAtTheEnds() {
        let limits = BidLimits(minimum: 20_100, maximum: 20_300)
        #expect(BidAmounts.raised(20_100, by: BidAmounts.step, in: limits) == 20_200)
        #expect(BidAmounts.raised(20_300, by: BidAmounts.step, in: limits) == 20_300)
        #expect(BidAmounts.lowered(20_200, in: limits) == 20_100)
        #expect(BidAmounts.lowered(20_100, in: limits) == 20_100)
        #expect(BidAmounts.canRaise(20_200, in: limits))
        #expect(!BidAmounts.canRaise(20_300, in: limits))
        #expect(BidAmounts.canLower(20_200, in: limits))
        #expect(!BidAmounts.canLower(20_100, in: limits))
    }

    @Test func chipsAreHundredFiveHundredAThousand() {
        #expect(BidAmounts.chips == [100, 500, 1_000])
    }

    @Test func chipsAddToTheAmountAndClampToTheMaximum() {
        let limits = BidLimits(minimum: 20_100, maximum: 21_000)
        #expect(BidAmounts.raised(20_100, by: 500, in: limits) == 20_600)
        #expect(BidAmounts.raised(20_600, by: 1_000, in: limits) == 21_000)
        #expect(BidAmounts.raised(21_000, by: 100, in: limits) == 21_000)
    }

    @Test func everyReachableAmountIsAcceptedByTheRules() throws {
        let state = bidTestState(try bidTestVehicle(current: 20_000, buyNow: 21_050))
        let limits = try #require(BidAmounts.limits(for: state))
        var amount = limits.minimum
        for delta in [100, 500, 1_000, 100, 500] {
            amount = BidAmounts.raised(amount, by: delta, in: limits)
            #expect(BidRules.validate(amount: amount, state: state, now: live) == .ok)
        }
    }
}
