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
        let data = try BuyerLedger.jsonEncoder.encode(ledger)
        #expect(try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: data) == ledger)
    }

    /// Pins the saved file's shape. Changing it breaks ledgers already on devices.
    @Test func goldenJSON() throws {
        let anchor = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var ledger = BuyerLedger(anchor: anchor, rivalEnabled: false)
        ledger.append(.bid(vehicleID: "a", amount: 20_100, at: anchor))
        ledger.append(.buyNow(vehicleID: "a", at: anchor.addingTimeInterval(5.5)))
        let golden = #"{"actions":[{"bid":{"amount":20100,"at":800000000,"vehicleID":"a"}},{"buyNow":{"at":800000005.5,"vehicleID":"a"}}],"anchor":800000000,"rivalEnabled":false}"#
        let encoded = try BuyerLedger.jsonEncoder.encode(ledger)
        #expect(String(decoding: encoded, as: UTF8.self) == golden)
        #expect(try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: Data(golden.utf8)) == ledger)
    }

    /// A ledger saved before `rivalEnabled` was added still reads, with the rival on as it was then.
    @Test func olderFilesReadWithTheRivalOn() throws {
        let anchor = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let old = #"{"actions":[{"bid":{"amount":20100,"at":800000000,"vehicleID":"a"}}],"anchor":800000000}"#
        let decoded = try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: Data(old.utf8))
        #expect(decoded == BuyerLedger(anchor: anchor, actions: [.bid(vehicleID: "a", amount: 20_100, at: anchor)], rivalEnabled: true))
    }

    @Test func datesKeepSubMillisecondPrecision() throws {
        let at = Date(timeIntervalSinceReferenceDate: 800_000_000.123456)
        var ledger = BuyerLedger(anchor: at)
        ledger.append(.bid(vehicleID: "a", amount: 10_000, at: at))
        let decoded = try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: BuyerLedger.jsonEncoder.encode(ledger))
        #expect(decoded.anchor == at)
        #expect(decoded.actions.first?.date == at)
    }
}
