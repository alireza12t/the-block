import SwiftUI

/// Shown at the top of Inventory, Detail and My bids while the device has no connection. It says
/// since when, that the list is the last one loaded, and that bidding is paused. The X folds it into a
/// thin "Offline" strip that can be opened again. At the accessibility text sizes it drops the icon
/// and the middle sentence, so it never fills a small screen.
/// The announcements for VoiceOver come from the shell, once, so two screens never repeat them.
struct OfflineBanner: View {
    static let message = "You're offline. Showing the last loaded auctions. Bidding is paused."
    static let backOnlineMessage = "You're back online."

    let since: Date?
    /// Folds the banner into the strip. Nil leaves out the X (the detail screen's copy scrolls away with the page).
    var collapse: (() -> Void)?
    /// On the detail screen the bid bar already says bidding is paused, so at the biggest sizes the
    /// banner keeps only the time and leaves the bar room.
    var bidBarSaysPaused = false

    @Environment(\.dynamicTypeSize) private var typeSize

    /// "Offline since 2:14 PM." The lot prices keep counting down on the device, so the banner names
    /// when the server was last reachable, not a price time.
    static func headline(since: Date?, now: Date = .now, calendar: Calendar = .current) -> String {
        guard let since else { return "You're offline." }
        return "Offline since \(sinceText(since, now: now, calendar: calendar))."
    }

    /// "2:14 PM" today, "Dec 12, 2:14 PM" on another day.
    static func sinceText(_ since: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        calendar.isDate(since, inSameDayAs: now)
            ? since.formatted(date: .omitted, time: .shortened)
            : since.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    static func text(since: Date?, short: Bool) -> String {
        short
            ? "\(headline(since: since)) Bidding is paused."
            : "\(headline(since: since)) Showing the last loaded auctions. Bidding is paused."
    }

    var body: some View {
        let big = typeSize.isAccessibilitySize
        HStack(alignment: .top, spacing: 8) {
            if !big {
                Image(systemName: "wifi.slash")
                    .padding(.top, 12)
                    .accessibilityHidden(true)
            }
            Text(big && bidBarSaysPaused ? Self.headline(since: since) : Self.text(since: since, short: big))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let collapse {
                Button(action: collapse) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide offline message")
                .accessibilityIdentifier("offline.hide")
            }
        }
        .foregroundStyle(BlockColor.warnInk)
        .padding(.leading, 16)
        .padding(.trailing, collapse == nil ? 16 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.warnFill)
        .overlay(alignment: .bottom) { BlockColor.warnLine.frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offline.banner")
    }
}

/// The offline banner folded away: one short line that still says the app is offline, and opens the
/// banner again. Capped in size so it stays a strip.
private struct OfflineStrip: View {
    let since: Date?
    let expand: () -> Void

    var body: some View {
        Button(action: expand) {
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash").accessibilityHidden(true)
                Text(since.map { "Offline · \(OfflineBanner.sinceText($0))" } ?? "Offline")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(BlockColor.warnInk)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(BlockColor.warnFill)
            .overlay(alignment: .bottom) { BlockColor.warnLine.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityLabel(OfflineBanner.text(since: since, short: true))
        .accessibilityHint("Shows the offline message")
        .accessibilityIdentifier("offline.strip")
    }
}

/// "Back online", for three seconds after the connection returns, then it gets out of the way.
private struct BackOnlineStrip: View {
    var body: some View {
        Label("Back online. Bidding is on again.", systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlockColor.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BlockColor.surface)
            .overlay(alignment: .bottom) { BlockColor.hairline.frame(height: 1) }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("offline.backOnline")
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
    /// Puts the offline banner at the top while `isOnline` is false, and "Back online" for a moment after.
    func offlineBanner(isOnline: Bool, since: Date?) -> some View {
        modifier(OfflineBannerModifier(isOnline: isOnline, since: since))
    }
}

private struct OfflineBannerModifier: ViewModifier {
    let isOnline: Bool
    let since: Date?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var collapsed = false
    @State private var showsBackOnline = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if !isOnline, collapsed {
                        OfflineStrip(since: since) { collapsed = false }
                            .slideIn(from: .top, reduceMotion: reduceMotion)
                    } else if !isOnline {
                        OfflineBanner(since: since) { collapsed = true }
                            .slideIn(from: .top, reduceMotion: reduceMotion)
                    } else if showsBackOnline {
                        BackOnlineStrip()
                            .slideIn(from: .top, reduceMotion: reduceMotion)
                    }
                }
                .clipped()
            }
            .animation(Motion.choose(Motion.standard, reduceMotion: reduceMotion), value: isOnline)
            .animation(Motion.choose(Motion.standard, reduceMotion: reduceMotion), value: collapsed)
            .animation(Motion.choose(Motion.standard, reduceMotion: reduceMotion), value: showsBackOnline)
            .onChange(of: isOnline) { old, new in
                if new, !old {
                    collapsed = false
                    showsBackOnline = true
                } else if !new {
                    showsBackOnline = false
                }
            }
            .task(id: showsBackOnline) {
                guard showsBackOnline else { return }
                try? await Task.sleep(for: Motion.tagLifetime)
                if !Task.isCancelled { showsBackOnline = false }
            }
    }
}

#Preview {
    VStack(spacing: 0) {
        OfflineBanner(since: .now) {}
        NoticeBanner(text: "Auctions restarted. Your earlier bids were cleared.") {}
    }
}
