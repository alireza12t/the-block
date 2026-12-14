import SwiftUI

/// Auction and bid states. Every one has an icon and a word, so color is never the only signal.
enum StatusKind: CaseIterable {
    case live, endingSoon, upcoming, ended, winning, outbid, won, bought

    var word: String {
        switch self {
        case .live: "Live"
        case .endingSoon: "Ending soon"
        case .upcoming: "Upcoming"
        case .ended: "Ended"
        case .winning: "Winning"
        case .outbid: "Outbid"
        case .won: "Won"
        case .bought: "Bought"
        }
    }

    var symbol: String {
        switch self {
        case .live: "dot.radiowaves.left.and.right"
        case .endingSoon: "hourglass"
        case .upcoming: "clock"
        case .ended: "flag"
        case .winning, .won, .bought: "checkmark"
        case .outbid: "exclamationmark.triangle.fill"
        }
    }

    fileprivate var fill: Color {
        switch self {
        case .live: BlockColor.liveFill
        case .endingSoon: BlockColor.endingSoonFill
        case .upcoming: BlockColor.upcomingFill
        case .ended: BlockColor.surface
        case .winning, .won, .bought: BlockColor.accent
        case .outbid: BlockColor.warnFill
        }
    }

    fileprivate var ink: Color {
        switch self {
        case .live: BlockColor.onLive
        case .endingSoon: BlockColor.onEndingSoon
        case .upcoming: BlockColor.onUpcoming
        case .ended: BlockColor.endedInk
        case .winning, .won, .bought: BlockColor.onAccent
        case .outbid: BlockColor.warnInk
        }
    }

    /// Outline only for the states that must differ from their neighbours by more than color.
    fileprivate var line: Color? {
        switch self {
        case .ended: BlockColor.endedInk
        case .outbid: BlockColor.warnLine
        default: nil
        }
    }
}

struct StatusBadge: View {
    let kind: StatusKind
    /// Extra text after the word, such as "3m 12s".
    var detail: String?
    /// How the detail is read aloud, such as "3 minutes 12 seconds". Defaults to `detail`.
    var spokenDetail: String?

    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: kind.symbol)
                .imageScale(.small)
                .symbolDraw(isEnabled: kind == .winning || kind == .won, trigger: kind)
                .symbolLive(isActive: kind == .live)
            // One line, so a narrow column shrinks the word a little instead of breaking "WINNING" in two.
            // The big text sizes may wrap between words.
            Text(label)
                .lineLimit(dynamicType.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
        .font(.caption.weight(.bold))
        .textCase(.uppercase)
        .foregroundStyle(kind.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(kind.fill, in: shape)
        .overlay {
            if let line = kind.line { shape.strokeBorder(line, lineWidth: 1.5) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 6, style: .continuous) }

    private var label: String {
        guard let detail else { return kind.word }
        return "\(kind.word) · \(detail)"
    }

    var accessibilityText: String {
        guard let detail = spokenDetail ?? detail else { return kind.word }
        return "\(kind.word), \(detail)"
    }
}

#Preview("All states") {
    VStack(alignment: .leading, spacing: 10) {
        ForEach(StatusKind.allCases, id: \.self) { StatusBadge(kind: $0) }
        StatusBadge(kind: .endingSoon, detail: "3m 12s", spokenDetail: "3 minutes 12 seconds")
    }
    .padding()
    .background(BlockColor.background)
}
