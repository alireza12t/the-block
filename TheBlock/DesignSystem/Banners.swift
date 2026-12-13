import SwiftUI

/// Shown at the top of Inventory, Detail and My bids while the device has no connection.
/// The announcements for VoiceOver come from the shell, once, so two screens never repeat them.
struct OfflineBanner: View {
    static let message = "You're offline. Showing the last loaded auctions. Bidding is paused."
    static let backOnlineMessage = "You're back online."

    var body: some View {
        Label {
            Text(Self.message)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "wifi.slash")
        }
        .foregroundStyle(BlockColor.warnInk)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.warnFill)
        .overlay(alignment: .bottom) { BlockColor.warnLine.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// A one-time message from the store, with a way to close it.
struct NoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss message")
        }
        .foregroundStyle(BlockColor.ink)
        .padding(.leading, 16)
        .padding(.vertical, 2)
        .background(BlockColor.surface)
        .overlay(alignment: .bottom) { BlockColor.hairline.frame(height: 1) }
        .accessibilityElement(children: .contain)
    }
}

/// What a pull to refresh says when it fails. Hidden while offline, because the offline banner already says so.
struct RefreshFailedNotice: View {
    @Binding var isShown: Bool
    let isOnline: Bool

    var body: some View {
        if isShown, isOnline {
            NoticeBanner(text: "Couldn't refresh. Showing the last loaded auctions.") { isShown = false }
        }
    }
}

extension View {
    /// Puts the offline banner at the top while `isOnline` is false.
    func offlineBanner(isOnline: Bool) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if !isOnline { OfflineBanner() }
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        OfflineBanner()
        NoticeBanner(text: "Auctions restarted. Your earlier bids were cleared.") {}
    }
}
