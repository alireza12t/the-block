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

/// The sessions by lot. The app shell owns it. Reading one creates it, so it keeps its own storage
/// out of observation: creating a session while a view draws must not redraw that view.
@MainActor @Observable
final class DetailSessions {
    @ObservationIgnored private var sessions: [String: DetailSession] = [:]
    @ObservationIgnored private let makeFlow: () -> BidFlow

    init(makeFlow: @escaping () -> BidFlow = { BidFlow(minimumSendingTime: LaunchConfiguration.current.sendingTime) }) {
        self.makeFlow = makeFlow
    }

    func session(for vehicleID: String) -> DetailSession {
        if let existing = sessions[vehicleID] { return existing }
        let session = DetailSession(bidFlow: makeFlow())
        sessions[vehicleID] = session
        return session
    }

    /// Forgets the lots that are no longer open anywhere, so reopening one starts a fresh screen.
    func prune(keeping open: Set<String>) {
        sessions = sessions.filter { open.contains($0.key) }
    }

    var openLotIDs: Set<String> { Set(sessions.keys) }
}
