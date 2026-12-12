import AuctionKit
import SwiftUI

/// What the outbid banner says and which lot its View button opens.
struct OutbidAlert: Identifiable, Equatable {
    let id = UUID()
    let vehicleID: String
    let message: String

    static func make(vehicle: Vehicle, currentBid: Int, locale: Locale = .current) -> OutbidAlert {
        let name = "\(vehicle.year.formatted(.number.grouping(.never))) \(vehicle.make) \(vehicle.model)"
        let price = AuctionFormat.price(currentBid, locale: locale)
        return OutbidAlert(vehicleID: vehicle.id, message: "You've been outbid on \(name). Current bid \(price).")
    }
}

/// Spoken, not shown, when a lot the buyer bid on ends.
enum EndedAnnouncement {
    static func message(vehicle: Vehicle, outcome: EndedOutcome) -> String? {
        let name = "\(vehicle.year.formatted(.number.grouping(.never))) \(vehicle.make) \(vehicle.model)"
        switch outcome {
        case .won, .wonByBuyNow: return "Auction ended. You won the \(name)."
        case .lostToHigherBid: return "Auction ended. You lost the \(name) to a higher bid."
        case .reserveNotMet: return "Auction ended. The \(name) didn't sell, because the reserve wasn't met."
        default: return nil
        }
    }
}

/// A card at the top of the screen. It stays until closed, replaced by a newer outbid, or the buyer
/// takes the lead again.
struct OutbidBanner: View {
    let alert: OutbidAlert
    let view: () -> Void
    let dismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .padding(.top, 12)
                .symbolBounce(value: alert.id)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(alert.message)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: view) { Text("View").foregroundStyle(BlockColor.warnFill) }
                    .buttonStyle(.borderedProminent)
                    .tint(BlockColor.warnInk)
                    .controlSize(.regular)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("outbid.view")
            }
            .padding(.vertical, 10)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss outbid message")
        }
        .foregroundStyle(BlockColor.warnInk)
        .padding(.leading, 14)
        .background(BlockColor.warnFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .frame(maxWidth: 640)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("outbid.banner")
    }
}

/// Mac menu commands reach the window through this: a menu item can't show a dialog by itself.
@MainActor @Observable
final class ShellCommands {
    var confirmingReset = false
}
