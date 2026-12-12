import AuctionKit
import SwiftUI

/// The status badge with the time left. The only view in a row that reads `store.now`, so the
/// once-a-second tick redraws this badge and not the row around it.
struct CountdownBadge: View {
    let state: LotState
    @Environment(AuctionStore.self) private var store

    var body: some View {
        switch state.phase {
        case .live(let endsAt, _):
            let left = endsAt.timeIntervalSince(store.now)
            StatusBadge(kind: state.statusKind, detail: CountdownFormat.short(left), spokenDetail: CountdownFormat.spoken(left))
        case .upcoming(let startsAt):
            let until = startsAt.timeIntervalSince(store.now)
            StatusBadge(kind: .upcoming, detail: "in \(CountdownFormat.short(until))", spokenDetail: "in \(CountdownFormat.spoken(until))")
        case .ended:
            StatusBadge(kind: .ended)
        }
    }
}

/// Makes the whole row one VoiceOver element with a full-words label. It reads the clock for the
/// time left, but rounded to the minute, so the label only changes once a minute.
struct LotRowAccessibility: ViewModifier {
    let content: LotRowContent
    @Environment(AuctionStore.self) private var store

    func body(content view: Content) -> some View {
        view
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.accessibilityLabel(timeText: content.timeLeftSpoken(now: store.now)))
    }
}
