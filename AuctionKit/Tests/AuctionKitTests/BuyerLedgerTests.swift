import Foundation
import Testing
@testable import AuctionKit

struct BuyerLedgerTests {
    let anchor = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func appendKeepsOrderAndLooksUpPerLot() {
        var ledger = BuyerLedger(anchor: anchor)
        let first = BuyerAction.bid(vehicleID: "a", amount: 10_000, at: anchor)
        let second = BuyerAction.bid(vehicleID: "b", amount: 5_000, at: anchor.addingTimeInterval(1))
        let third = BuyerAction.buyNow(vehicleID: "a", at: anchor.addingTimeInterval(2))
        ledger.append(first)
        ledger.append(second)
        ledger.append(third)
        #expect(ledger.actions == [first, second, third])
        #expect(ledger.actions(for: "a") == [first, third])
        #expect(ledger.actions(for: "b") == [second])
        #expect(ledger.actions(for: "c").isEmpty)
    }

    @Test func actionAccessors() {
        let bid = BuyerAction.bid(vehicleID: "a", amount: 10_000, at: anchor)
        let buy = BuyerAction.buyNow(vehicleID: "b", at: anchor.addingTimeInterval(5))
        #expect(bid.vehicleID == "a")
        #expect(bid.date == anchor)
        #expect(buy.vehicleID == "b")
        #expect(buy.date == anchor.addingTimeInterval(5))
    }

    @Test func roundTripsThroughJSON() throws {
        var ledger = BuyerLedger(anchor: anchor)
        ledger.append(.bid(vehicleID: "a", amount: 10_000, at: anchor.addingTimeInterval(1.5)))
        ledger.append(.buyNow(vehicleID: "a", at: anchor.addingTimeInterval(9)))
        let data = try JSONEncoder().encode(ledger)
        #expect(try JSONDecoder().decode(BuyerLedger.self, from: data) == ledger)
    }
}
