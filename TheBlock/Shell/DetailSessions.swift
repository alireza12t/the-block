import Foundation
import Observation

/// One lot's open bid work: the bid in progress and which sheet is up. It lives above the screen
/// that shows the lot, so a switch between tabs and split view (a Pro Max turning on its side)
/// brings the same sheet and amount back instead of starting over.
@MainActor @Observable
final class DetailSession {
    let bidFlow: BidFlow
    var presentedSheet: DetailSheet?

    init(bidFlow: BidFlow) {
        self.bidFlow = bidFlow
    }
}

/// Which lot, opened from which list. The same lot open in Inventory and in My bids is two screens
/// with two sessions, so a sheet presented in one never shows in the other.
struct DetailKey: Hashable {
    let stack: ShellSection
    let lotID: String
}

/// Which lots are open and where, in tabs (a path per list) or in split view (one selection).
/// Pure values, so the moves between the two layouts can be tested.
struct ShellSelection: Equatable {
    var section: ShellSection?
    var selectedID: String?
    var inventoryPath: [String] = []
    var myBidsPath: [String] = []

    /// Moves what is open between the two layouts, then empties the layout being left, so a lot
    /// that was open there can't come back with its old banner and amount after it was deselected.
    mutating func carry(toTabs tabs: Bool) {
        if tabs {
            if let id = selectedID {
                if section == .myBids {
                    if myBidsPath.last != id { myBidsPath.append(id) }
                } else if inventoryPath.last != id {
                    inventoryPath.append(id)
                }
            }
            selectedID = nil
        } else {
            selectedID = (section == .myBids ? myBidsPath.last : inventoryPath.last) ?? selectedID
            inventoryPath = []
            myBidsPath = []
        }
    }

    /// The screens that are open right now.
    var openKeys: Set<DetailKey> {
        var keys = Set(inventoryPath.map { DetailKey(stack: .inventory, lotID: $0) })
        keys.formUnion(myBidsPath.map { DetailKey(stack: .myBids, lotID: $0) })
        if let selectedID { keys.insert(DetailKey(stack: section ?? .inventory, lotID: selectedID)) }
        return keys
    }
}

/// The sessions by screen. The app shell owns it. Reading one creates it, so it keeps its own storage
/// out of observation: creating a session while a view draws must not redraw that view.
@MainActor @Observable
final class DetailSessions {
    @ObservationIgnored private var sessions: [DetailKey: DetailSession] = [:]
    @ObservationIgnored private let makeFlow: () -> BidFlow

    init(makeFlow: @escaping () -> BidFlow = { BidFlow(minimumSendingTime: LaunchConfiguration.current.sendingTime) }) {
        self.makeFlow = makeFlow
    }

    func session(for key: DetailKey) -> DetailSession {
        if let existing = sessions[key] { return existing }
        let session = DetailSession(bidFlow: makeFlow())
        sessions[key] = session
        return session
    }

    /// Forgets the screens that are no longer open, so reopening one starts fresh.
    func prune(keeping open: Set<DetailKey>) {
        sessions = sessions.filter { open.contains($0.key) }
    }

    var openKeys: Set<DetailKey> { Set(sessions.keys) }
}
