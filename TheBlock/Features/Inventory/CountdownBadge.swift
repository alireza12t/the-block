import AuctionKit
import SwiftUI

/// The status badge with the time left. The only view in a row that reads `store.now`, so the
/// once-a-second tick redraws this badge and not the row around it.
struct CountdownBadge: View {
    let state: LotState
    @Environment(AuctionStore.self) private var store
    @ScaledMetric(relativeTo: .caption) private var ringSize: CGFloat = 16
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        switch state.phase {
        case .live(let endsAt, _):
            let left = endsAt.timeIntervalSince(store.now)
            // In the last five minutes a small ring drains beside the badge. Calm rows have none. At the
            // accessibility sizes the ring goes under the badge, so the badge keeps the row's width.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 6))
            layout {
                if typeSize.isAccessibilitySize {
                    badge(left)
                    ring(left)
                } else {
                    ring(left)
                    badge(left)
                }
            }
        case .upcoming(let startsAt):
            let until = startsAt.timeIntervalSince(store.now)
            StatusBadge(kind: .upcoming, detail: "in \(CountdownFormat.short(until))", spokenDetail: "in \(CountdownFormat.spoken(until))")
        case .ended:
            StatusBadge(kind: .ended)
        }
    }

    @ViewBuilder private func ring(_ left: TimeInterval) -> some View {
        if CountdownUrgency.of(remaining: left) != .calm {
            CountdownRing(remaining: left, showsTicks: false, lineWidth: 2.5)
                .frame(width: ringSize, height: ringSize)
        }
    }

    private func badge(_ left: TimeInterval) -> some View {
        StatusBadge(kind: state.statusKind, detail: CountdownFormat.short(left), spokenDetail: CountdownFormat.spoken(left))
    }
}

/// Makes the whole row one VoiceOver element with a full-words label. It reads `store.nowMinute`, which
/// changes once a minute, so the label is rebuilt once a minute and not every second.
struct LotRowAccessibility: ViewModifier {
    let content: LotRowContent
    @Environment(AuctionStore.self) private var store

    func body(content view: Content) -> some View {
        // Ended lots have no time left, so they never read the clock at all.
        let timeText = content.state.phase.kind == .ended ? nil : content.timeLeftSpoken(now: store.nowMinute)
        return view
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.accessibilityLabel(timeText: timeText))
    }
}
