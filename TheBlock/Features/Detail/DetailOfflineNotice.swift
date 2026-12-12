import SwiftUI

/// The offline banner for the detail screen. Task 7 builds the shared `OfflineBanner`; when it lands
/// on main, replace this with it. Kept private to this feature so the two don't clash.
struct DetailOfflineNotice: View {
    var body: some View {
        Label(DetailCopy.offlineBanner, systemImage: "wifi.slash")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlockColor.warnInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(BlockColor.warnFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 1.5) }
            .accessibilityElement(children: .combine)
            .onAppear { AccessibilityNotification.Announcement(DetailCopy.offlineBanner).post() }
    }
}
