import Foundation

extension LotPhase {
    /// The phase without its dates, for comparing "did the lot move between lists".
    public var kind: AuctionPhase {
        switch self {
        case .upcoming: .upcoming
        case .live: .live
        case .ended: .ended
        }
    }
}

/// Something that changed on a lot between two looks at it.
public enum AuctionEvent: Sendable, Hashable {
    /// The buyer was the high bidder and another dealer now is. `currentBid` is the new price.
    case outbid(vehicleID: String, currentBid: Int)
    /// The lot moved between Upcoming, Live and Ended. `to` carries the outcome when it ended.
    case phaseChanged(vehicleID: String, from: AuctionPhase, to: LotPhase)

    /// What changed from `old` to `new` (two states of the same lot), in the order to show it.
    public static func changes(from old: LotState, to new: LotState) -> [AuctionEvent] {
        var events: [AuctionEvent] = []
        if old.phase.kind != new.phase.kind {
            events.append(.phaseChanged(vehicleID: new.vehicleID, from: old.phase.kind, to: new.phase))
        }
        if old.leader == .buyer, new.leader == .otherDealer, new.buyerInvolved, let bid = new.currentBid {
            events.append(.outbid(vehicleID: new.vehicleID, currentBid: bid))
        }
        return events
    }
}
