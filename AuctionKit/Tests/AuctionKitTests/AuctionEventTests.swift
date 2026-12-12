import Foundation
import Testing
@testable import AuctionKit

struct AuctionEventTests {
    let vehicle = Fixture.vehicle(currentBid: 10_000)

    @Test func nothingChangedGivesNoEvents() {
        let state = Fixture.state(vehicle)
        #expect(AuctionEvent.changes(from: state, to: state).isEmpty)
    }

    @Test func rivalReplyToTheBuyerIsAnOutbid() {
        let actions = [Fixture.bid(vehicle, 10_100, at: Fixture.live)]
        let rival = StepRival(delay: 5)
        let before = Fixture.state(vehicle, actions, rival: rival, now: Fixture.live.addingTimeInterval(1))
        let after = Fixture.state(vehicle, actions, rival: rival, now: Fixture.live.addingTimeInterval(6))
        #expect(AuctionEvent.changes(from: before, to: after) == [.outbid(vehicleID: vehicle.id, currentBid: 10_200)])
    }

    @Test func theBuyersOwnBidIsNotAnOutbid() {
        let before = Fixture.state(vehicle)
        let after = Fixture.state(vehicle, [Fixture.bid(vehicle, 10_100, at: Fixture.live)])
        #expect(AuctionEvent.changes(from: before, to: after).isEmpty)
    }

    @Test func otherDealersLeadingAfterOtherDealersIsNotAnOutbid() {
        // The buyer never bid, so there is nothing to be outbid on.
        let before = Fixture.state(vehicle, now: Fixture.live)
        let after = Fixture.state(vehicle, now: Fixture.live.addingTimeInterval(60))
        #expect(AuctionEvent.changes(from: before, to: after).isEmpty)
    }

    @Test func movingBetweenPhasesIsReported() {
        let upcoming = Fixture.state(vehicle, now: Fixture.beforeStart)
        let live = Fixture.state(vehicle, now: Fixture.live)
        let ended = Fixture.state(vehicle, now: Fixture.afterEnd)
        #expect(AuctionEvent.changes(from: upcoming, to: live) == [.phaseChanged(vehicleID: vehicle.id, from: .upcoming, to: live.phase)])
        #expect(AuctionEvent.changes(from: live, to: ended) == [.phaseChanged(vehicleID: vehicle.id, from: .live, to: ended.phase)])
    }

    @Test func endingSoonIsNotAPhaseChange() {
        let live = Fixture.state(vehicle, now: Fixture.live)
        let soon = Fixture.state(vehicle, now: Fixture.window.endsAt.addingTimeInterval(-60))
        #expect(live.phase != soon.phase)
        #expect(AuctionEvent.changes(from: live, to: soon).isEmpty)
    }
}
