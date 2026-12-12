import AuctionKit
import SwiftUI

/// The floating bar at the bottom of the detail screen. Glass holds buttons only. The reason a
/// button is off sits above it on a solid card, never inside the glass.
struct DetailBidBar: View {
    let model: BidBarModel
    let onBid: () -> Void
    let onBuyNow: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if let reason = model.reason {
                Label(reason, systemImage: "info.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BlockColor.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(BlockColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BlockColor.hairline) }
                    .accessibilityIdentifier("detail.bar.reason")
                    .onAppear { announce(reason) }
                    .onChange(of: reason) { _, new in announce(new) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buyNowButton.fixedSize(horizontal: true, vertical: false); bidButton }
                VStack(spacing: 8) { bidButton; buyNowButton }
            }
            // Two stacked buttons at the largest sizes would cover a quarter of the screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(8)
            .glassBar(in: RoundedRectangle(cornerRadius: 34, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .padding(.top, 4)
    }

    private func announce(_ reason: String) {
        if model.announcesReason { AccessibilityNotification.Announcement(reason).post() }
    }

    @ViewBuilder private var buyNowButton: some View {
        if let price = model.buyNowPrice {
            Button("Buy now", action: onBuyNow)
                .buttonStyle(BarButtonStyle(prominent: false))
                .disabled(!model.canBuyNow)
                .accessibilityLabel("Buy now for \(AuctionFormat.price(price))")
                .accessibilityInputLabels(["Buy now"])
                .accessibilityIdentifier("detail.buyNow")
        }
    }

    @ViewBuilder private var bidButton: some View {
        switch model.primary {
        case .bid(let amount):
            Button("Bid \(AuctionFormat.price(amount))", action: onBid)
                .buttonStyle(BarButtonStyle(prominent: true))
                .disabled(!model.canBid)
                .accessibilityLabel("Place a bid of \(AuctionFormat.price(amount))")
                .accessibilityInputLabels(["Bid", "Place bid"])
                .accessibilityIdentifier("detail.bid")
        case .opensAt(let date):
            OpensInButton(date: date)
        }
    }
}

/// The disabled "Opens in 2h 30m" button on an upcoming lot.
private struct OpensInButton: View {
    let date: Date
    @Environment(AuctionStore.self) private var store

    var body: some View {
        let now = store.now
        Button("Opens in \(DetailCopy.remaining(until: date, now: now))") {}
            .buttonStyle(BarButtonStyle(prominent: true))
            .disabled(true)
            .accessibilityLabel("Bidding is not open yet. Opens in \(DetailCopy.spokenRemaining(until: date, now: now))")
    }
}

private struct BarButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .headline : .subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(foreground)
            .background(fill, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }

    private var foreground: Color {
        guard isEnabled else { return BlockColor.ink2 }
        return prominent ? BlockColor.onAccent : BlockColor.ink
    }

    private var fill: Color {
        guard isEnabled else { return BlockColor.field }
        return prominent ? BlockColor.accent : BlockColor.field.opacity(0.85)
    }
}
