import SwiftUI

/// The one-time first-launch question. Settings can ask it again.
enum WelcomeSetting {
    static let storageKey = "hasSeenWelcome"
}

extension BrowsingView {
    var title: String {
        switch self {
        case .comfortable: "Comfortable"
        case .compact: "Compact"
        }
    }

    /// One plain sentence, the same wording on the welcome screen.
    var summary: String {
        switch self {
        case .comfortable: "Big photos and text, one car at a time, every term in plain words."
        case .compact: "More cars on screen, with key numbers in short form."
        }
    }
}

struct WelcomeView: View {
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable
    @AppStorage(WelcomeSetting.storageKey) private var hasSeenWelcome = false
    /// Held here until Continue, so backing out of the choice changes nothing.
    @State private var choice: BrowsingView?
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    /// A phone on its side is too short for two stacked cards: the second would hide below the fold.
    private var sideBySide: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    private var selected: BrowsingView { choice ?? browsingView }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "car.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(BlockColor.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome to The Block")
                        .font(.title.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("How would you like to see cars?")
                        .font(.title3)
                        .foregroundStyle(BlockColor.ink2)
                }
                choices
                Text("Bidding works the same in both. You can change this any time in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(BlockColor.ink2)
            }
            .padding(sideBySide ? 12 : 20)
            .frame(maxWidth: sideBySide ? 900 : 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { continueBar }
        .background(BlockColor.background)
        .foregroundStyle(BlockColor.ink)
    }

    @ViewBuilder private var choices: some View {
        let cards = ForEach(Array(BrowsingView.allCases.enumerated()), id: \.element) { index, option in
            WelcomeChoiceCard(option: option, position: index + 1, count: BrowsingView.allCases.count, isSelected: selected == option) {
                choice = option
            }
        }
        if sideBySide {
            HStack(alignment: .top, spacing: 12) { cards }
        } else {
            VStack(spacing: 10) { cards }
        }
    }

    private var continueBar: some View {
        Button {
            browsingView = selected
            hasSeenWelcome = true
        } label: {
            Text("Continue")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(BlockColor.onAccent)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(BlockColor.accent)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("welcome.continue")
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(BlockColor.background)
    }
}

private struct WelcomeChoiceCard: View {
    let option: BrowsingView
    let position: Int
    let count: Int
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(option.title).font(.title3.weight(.semibold))
                    Spacer(minLength: 8)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(BlockColor.accent)
                            .symbolDraw()
                    } else {
                        Image(systemName: "circle").foregroundStyle(BlockColor.controlBorder)
                    }
                }
                Text(option.summary)
                    .font(.body)
                    .foregroundStyle(BlockColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                BrowsingPreview(option: option)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .background(BlockColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? BlockColor.accent : BlockColor.controlBorder, lineWidth: isSelected ? 3 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(option.title)
        .accessibilityValue("\(position) of \(count)")
        .accessibilityHint(option.summary)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("welcome.\(option.rawValue)")
    }
}

/// A small drawing of what the list looks like. Shapes only, so it needs no photos or data.
private struct BrowsingPreview: View {
    let option: BrowsingView

    var body: some View {
        Group {
            switch option {
            case .comfortable: comfortable
            case .compact: compact
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var comfortable: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(BlockColor.photoTile)
                .aspectRatio(16.0 / 4.0, contentMode: .fit)
            bar(0.55, height: 10)
            bar(0.35, height: 8)
        }
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(BlockColor.photoTile)
                        .frame(width: 36, height: 27)
                    VStack(alignment: .leading, spacing: 4) {
                        bar(0.6, height: 7)
                        bar(0.4, height: 6)
                    }
                }
            }
        }
    }

    private func bar(_ fraction: CGFloat, height: CGFloat) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                .fill(BlockColor.hairline)
                .frame(width: proxy.size.width * fraction)
        }
        .frame(height: height)
    }
}

#Preview {
    WelcomeView()
}
