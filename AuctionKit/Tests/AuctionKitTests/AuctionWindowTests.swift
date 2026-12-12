import Foundation
import Testing
@testable import AuctionKit

struct AuctionWindowTests {
    let start = Date(timeIntervalSince1970: 1_000_000)
    var window: AuctionWindow { AuctionWindow(startsAt: start, endsAt: start.addingTimeInterval(86_400)) }

    @Test func phaseBoundaries() {
        #expect(window.phase(at: start.addingTimeInterval(-1)) == .upcoming)
        #expect(window.phase(at: start) == .live)
        #expect(window.phase(at: window.endsAt.addingTimeInterval(-1)) == .live)
        #expect(window.phase(at: window.endsAt) == .ended)
    }

    @Test func endingSoonBoundaries() {
        let end = window.endsAt
        #expect(!window.isEndingSoon(at: end.addingTimeInterval(-300)))
        #expect(window.isEndingSoon(at: end.addingTimeInterval(-299)))
        #expect(!window.isEndingSoon(at: end))
        #expect(!window.isEndingSoon(at: start.addingTimeInterval(-10)))
    }
}
