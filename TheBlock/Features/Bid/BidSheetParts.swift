import AuctionKit
import SwiftUI

/// The frame both sheets share: a title, scrolling content, and a footer that stays in view.
/// Medium and large on iPhone, a form-sized sheet on iPad and Mac. While a request is on its way
/// the sheet can't be swiped or Escaped away.
struct BidSheetScaffold<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    let isSending: Bool
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.title2.bold())
                        .foregroundStyle(BlockColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(BlockColor.ink2)
                }
                .accessibilityElement(children: .combine)
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                // Two huge buttons would fill the sheet and hide what the bid is for.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
                .background(BlockColor.surface)
                .overlay(alignment: .top) { Divider() }
        }
        .interactiveDismissDisabled(isSending)
        // At accessibility text sizes half a sheet holds almost nothing, so it opens full height.
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        // Solid, not glass: prices and rules must stay readable over the busy screen behind (iOS 26 sheets blur it through).
        .presentationBackground(BlockColor.surface)
        .presentationSizing(.form)
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 560, idealHeight: 600)
        #endif
    }
}

/// A grey card of label and value rows.
struct BidSummaryCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BlockColor.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// "Current bid        $34,000 · 9 bids". Stacks at large text sizes.
struct BidSummaryRow<Value: View>: View {
    let label: String
    @ViewBuilder let value: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).foregroundStyle(BlockColor.ink2).accessibilityIdentifier("bid.summary.label")
                Spacer(minLength: 12)
                value.multilineTextAlignment(.trailing).accessibilityIdentifier("bid.summary.value")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(BlockColor.ink2).accessibilityIdentifier("bid.summary.label")
                value.accessibilityIdentifier("bid.summary.value")
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// The seconds left. The only view in the sheets that reads the once-a-second clock.
struct BidTimeLeftValue: View {
    let state: LotState
    @Environment(AuctionStore.self) private var store

    var body: some View {
        if case .live(let endsAt, _) = state.phase {
            let now = store.now
            Text(DetailCopy.remaining(until: endsAt, now: now))
                .bold()
                .foregroundStyle(BlockColor.ink)
                .accessibilityLabel(DetailCopy.spokenRemaining(until: endsAt, now: now))
        } else {
            Text("Closed").bold().foregroundStyle(BlockColor.ink)
        }
    }
}

/// The inline error: an icon and words, never color alone.
struct BidFailureBlock: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(BlockColor.warnText)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BlockColor.warnInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.warnFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 1.5) }
        .accessibilityElement(children: .combine)
    }
}

/// A plain line of explanation above the buttons ("Bidding is paused while you're offline.").
struct BidReasonLine: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlockColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

/// Cancel and the confirm button. The confirm button is a spinner and words while sending.
struct BidConfirmRow: View {
    let confirmTitle: String
    let sendingTitle: String
    let isSending: Bool
    let canConfirm: Bool
    let confirmSymbol: String?
    let confirmIdentifier: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { cancel.fixedSize(horizontal: true, vertical: false); confirm }
            VStack(spacing: 10) { confirm; cancel }
        }
    }

    private var cancel: some View {
        Button("Cancel", action: onCancel)
            .buttonStyle(SheetButtonStyle(prominent: false))
            .disabled(isSending)
            #if os(macOS)
            .keyboardShortcut(.cancelAction)
            #endif
            .accessibilityIdentifier("bid.cancel")
    }

    private var confirm: some View {
        Button(action: onConfirm) {
            if isSending {
                HStack(spacing: 10) {
                    ProgressView().tint(BlockColor.onAccent)
                    Text(sendingTitle)
                }
            } else if let confirmSymbol {
                Label(confirmTitle, systemImage: confirmSymbol)
            } else {
                Text(confirmTitle)
            }
        }
        .buttonStyle(SheetButtonStyle(prominent: true, showsAsBusy: isSending))
        .disabled(isSending || !canConfirm)
        .accessibilityIdentifier(confirmIdentifier)
    }
}

/// The big capsule buttons at the foot of a sheet: filled for the main action, outlined for Cancel.
struct SheetButtonStyle: ButtonStyle {
    let prominent: Bool
    /// Keeps the filled look while a spinner shows, even though the button is disabled.
    var showsAsBusy = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: prominent ? .infinity : nil, minHeight: 52)
            .foregroundStyle(foreground)
            .background(prominent ? fill : Color.clear, in: Capsule())
            .overlay { if !prominent { Capsule().strokeBorder(border, lineWidth: 1.5) } }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }

    private var active: Bool { isEnabled || showsAsBusy }

    private var foreground: Color {
        guard active else { return BlockColor.ink2 }
        return prominent ? BlockColor.onAccent : BlockColor.accent
    }

    private var fill: Color { active ? BlockColor.accent : BlockColor.field }
    private var border: Color { active ? BlockColor.accent : BlockColor.controlBorder }
}

/// The message left on the detail screen after a bid, a purchase, or a request that couldn't go through.
struct BidResultBannerView: View {
    let banner: BidResultBanner
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(isSuccess ? BlockColor.onAccent : BlockColor.warnText)
                .symbolDraw(isEnabled: isSuccess)
                .accessibilityHidden(true)
            Text(banner.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSuccess ? BlockColor.onAccent : BlockColor.warnInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("bid.banner.message")
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isSuccess ? BlockColor.onAccent : BlockColor.warnInk)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
            .accessibilityIdentifier("bid.banner.dismiss")
        }
        .padding(.leading, 14)
        .padding(.vertical, 2)
        .background(isSuccess ? BlockColor.accent : BlockColor.warnFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if !isSuccess { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 1.5) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bid.banner")
    }

    private var isSuccess: Bool { banner.kind == .success }
}
