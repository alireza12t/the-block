import AuctionKit
import Foundation

/// The groups on the My bids screen, in the order they appear.
enum MyBidsGroup: CaseIterable, Hashable {
    /// Live lots where another dealer is now the high bidder.
    case outbid
    case winning
    case won
    /// Ended without the buyer winning: lost to a higher bid, or the reserve wasn't met.
    case lostOrEnded

    var title: String {
        switch self {
        case .outbid: "Needs attention"
        case .winning: "Winning"
        case .won: "Won"
        case .lostOrEnded: "Lost or ended"
        }
    }

    /// Where a lot the buyer is involved in belongs.
    static func group(for state: LotState) -> MyBidsGroup {
        switch state.phase {
        case .ended(let outcome):
            switch outcome {
            case .won, .wonByBuyNow: .won
            default: .lostOrEnded
            }
        case .live, .upcoming:
            state.leader == .buyer ? .winning : .outbid
        }
    }
}

struct MyBidsSection: Identifiable, Equatable {
    let group: MyBidsGroup
    let vehicles: [Vehicle]

    var id: MyBidsGroup { group }
}

enum MyBids {
    /// Lots the buyer bid on or bought, in groups. Empty groups are left out. Live lots come
    /// ending-soonest first, ended lots most recently ended first.
    static func sections(from lots: [(vehicle: Vehicle, state: LotState)]) -> [MyBidsSection] {
        let involved = lots.filter { $0.state.buyerInvolved }
        let grouped = Dictionary(grouping: involved) { MyBidsGroup.group(for: $0.state) }
        return MyBidsGroup.allCases.compactMap { group in
            guard let members = grouped[group], !members.isEmpty else { return nil }
            let ended = group == .won || group == .lostOrEnded
            let sorted = members.sorted { a, b in
                let (x, y) = (a.state.window.endsAt, b.state.window.endsAt)
                if x != y { return ended ? x > y : x < y }
                return a.vehicle.id < b.vehicle.id
            }
            return MyBidsSection(group: group, vehicles: sorted.map(\.vehicle))
        }
    }

    /// Lots where the buyer was high bidder and isn't now, while the auction is still on.
    static func outbidCount(in lots: [(vehicle: Vehicle, state: LotState)]) -> Int {
        lots.filter { $0.state.buyerInvolved && MyBidsGroup.group(for: $0.state) == .outbid }.count
    }
}

extension AuctionStore {
    /// Only lots with a saved action can be in My bids, so this reads those and not all 200.
    private var buyerLots: [(vehicle: Vehicle, state: LotState)] {
        var seen: Set<String> = []
        return ledger.actions.compactMap { action in
            guard seen.insert(action.vehicleID).inserted,
                  let vehicle = vehicle(withID: action.vehicleID),
                  let state = state(forVehicleID: action.vehicleID)
            else { return nil }
            return (vehicle, state)
        }
    }

    var myBidsSections: [MyBidsSection] { MyBids.sections(from: buyerLots) }

    /// The number on the My bids tab.
    var outbidCount: Int { MyBids.outbidCount(in: buyerLots) }
}
