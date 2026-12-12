import Foundation
import Testing
@testable import AuctionKit

struct AuctionDeskTests {
    let vehicle = Fixture.vehicle(currentBid: 10_000, buyNow: 30_000)

    private func receive(_ request: BidRequest, ledger: inout BuyerLedger, now: Date = Fixture.live) -> Result<BidReceipt, AuctionServiceError> {
        AuctionDesk.receive(request, vehicle: vehicle, window: Fixture.window, ledger: &ledger, rival: NoRival(), now: now)
    }

    @Test func acceptedBidIsAppendedAtNow() throws {
        var ledger = BuyerLedger(anchor: Fixture.start)
        let receipt = try receive(.bid(amount: 10_100), ledger: &ledger).get()
        #expect(ledger.actions == [.bid(vehicleID: vehicle.id, amount: 10_100, at: Fixture.live)])
        #expect(receipt.lot.currentBid == 10_100)
        #expect(receipt.lot.leader == .buyer)
    }

    @Test func rejectionsCarryTheRuleAndSaveNothing() {
        var ledger = BuyerLedger(anchor: Fixture.start)
        #expect(receive(.bid(amount: 10_000), ledger: &ledger) == .failure(.bidRejected(.belowMinimum(minimum: 10_100))))
        #expect(receive(.bid(amount: 10_150), ledger: &ledger) == .failure(.bidRejected(.notAStep)))
        #expect(receive(.bid(amount: 30_000), ledger: &ledger) == .failure(.bidRejected(.atOrAboveBuyNow)))
        #expect(receive(.bid(amount: 10_100), ledger: &ledger, now: Fixture.beforeStart) == .failure(.bidRejected(.notOpenYet)))
        #expect(receive(.buyNow, ledger: &ledger, now: Fixture.afterEnd) == .failure(.buyNowRejected(.ended)))
        #expect(ledger.actions.isEmpty)
    }

    @Test func secondBidWhileLeadingIsRejected() throws {
        var ledger = BuyerLedger(anchor: Fixture.start)
        _ = try receive(.bid(amount: 10_100), ledger: &ledger).get()
        #expect(receive(.bid(amount: 10_200), ledger: &ledger) == .failure(.bidRejected(.alreadyLeading)))
        #expect(ledger.actions.count == 1)
    }

    @Test func buyNowEndsTheLot() throws {
        var ledger = BuyerLedger(anchor: Fixture.start)
        let receipt = try receive(.buyNow, ledger: &ledger).get()
        #expect(receipt.lot.isBought)
        #expect(receive(.buyNow, ledger: &ledger) == .failure(.buyNowRejected(.alreadyBought)))
    }
}
