import AuctionKit
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// What the outbid banner says and which lot its View button opens.
struct OutbidAlert: Identifiable, Equatable {
    let id = UUID()
    let vehicleID: String
    /// The ledger anchor when it happened. A reset changes the anchor, which drops the alert.
    let anchor: Date
    let message: String
    /// The same facts in fewer words, for the biggest text sizes: the car's name and the price stay.
    let shortMessage: String

    static func make(vehicle: Vehicle, currentBid: Int, anchor: Date = .distantPast, locale: Locale = .current) -> OutbidAlert {
        let name = vehicle.name
        let price = AuctionFormat.price(currentBid, locale: locale)
        return OutbidAlert(
            vehicleID: vehicle.id,
            anchor: anchor,
            message: "You've been outbid on \(name). Current bid \(price).",
            shortMessage: "Outbid on \(name). Now \(price)."
        )
    }

    /// The alert only stands while the buyer is in the lot, another dealer leads, and it is still live.
    static func isStillTrue(_ state: LotState?) -> Bool {
        guard let state, state.buyerInvolved, state.leader != .buyer, case .live = state.phase else { return false }
        return true
    }
}

/// Spoken, not shown, when a lot the buyer bid on ends.
enum EndedAnnouncement {
    static func message(vehicle: Vehicle, outcome: EndedOutcome) -> String? {
        let name = vehicle.name
        switch outcome {
        case .won, .wonByBuyNow: return "Auction ended. You won the \(name)."
        case .lostToHigherBid: return "Auction ended. You lost the \(name) to a higher bid."
        case .reserveNotMet: return "Auction ended. The \(name) didn't sell, because the reserve wasn't met."
        default: return nil
        }
    }
}

/// The one consumer of the store's events, shared by every window. It keeps the outbids that are
/// still true and speaks lot endings. Windows only show what it holds.
@MainActor @Observable
final class OutbidCenter {
    private let store: AuctionStore
    /// False while the welcome screen is up, so nothing piles up behind it.
    @ObservationIgnored private let canShow: () -> Bool
    @ObservationIgnored private var observing = false
    private var held: [OutbidAlert] = []
    /// Counts new outbids, for the haptic.
    private(set) var shownCount = 0

    init(store: AuctionStore, canShow: @escaping () -> Bool = OutbidCenter.welcomeIsDone) {
        self.store = store
        self.canShow = canShow
    }

    nonisolated static func welcomeIsDone() -> Bool {
        UserDefaults.standard.bool(forKey: WelcomeSetting.storageKey) || LaunchConfiguration.current.skipOnboarding
    }

    /// Safe to call from every window: only the first call starts listening.
    func start() {
        guard !observing else { return }
        observing = true
        consume()
        track()
    }

    private func track() {
        withObservationTracking {
            _ = store.events
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.consume()
                self?.track()
            }
        }
    }

    func consume() {
        let events = store.drainEvents()
        guard !events.isEmpty else { return }
        let showing = canShow()
        for event in events {
            switch event {
            case .outbid(let id, let bid):
                guard showing, let vehicle = store.vehicle(withID: id) else { continue }
                let alert = OutbidAlert.make(vehicle: vehicle, currentBid: bid, anchor: store.ledger.anchor)
                held.removeAll { $0.vehicleID == id }
                held.append(alert)
                shownCount += 1
                AccessibilityNotification.Announcement(alert.message).post()
            case .phaseChanged(let id, _, .ended(let outcome)):
                guard showing, let vehicle = store.vehicle(withID: id),
                      let message = EndedAnnouncement.message(vehicle: vehicle, outcome: outcome) else { continue }
                AccessibilityNotification.Announcement(message).post()
            case .phaseChanged:
                break
            }
        }
    }

    /// The alerts that are still true right now. Reads lot states, so a view calling it redraws when they change.
    var alerts: [OutbidAlert] {
        held.filter { $0.anchor == store.ledger.anchor && OutbidAlert.isStillTrue(store.state(forVehicleID: $0.vehicleID)) }
    }

    func dismissAll() {
        held = []
    }
}

enum VoiceOver {
    static var isRunning: Bool {
        #if os(iOS)
        UIAccessibility.isVoiceOverRunning
        #else
        NSWorkspace.shared.isVoiceOverEnabled
        #endif
    }
}

/// A bar at the top of the screen that pushes the content down. One outbid names the car; several
/// say how many. It goes away after a few seconds, unless VoiceOver is on.
struct OutbidBanner: View {
    let alerts: [OutbidAlert]
    /// The lot already on screen next to the banner. Its alert has no View button: it goes nowhere new.
    var onScreenLotID: Vehicle.ID?
    /// True in the narrow list column of the split view, where the roomy layout would crowd the list.
    var inNarrowColumn = false
    let view: () -> Void
    let dismiss: () -> Void

    @AccessibilityFocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    private var message: String {
        alerts.count == 1 ? alerts[0].message : "Outbid on \(alerts.count) lots."
    }

    /// At the accessibility sizes: fewer words, no icon, and the buttons on their own line under the
    /// text, so the text has the whole width and the banner stays a few lines tall.
    private var isBig: Bool { typeSize.isAccessibilitySize && !isTight }

    private var shownMessage: String {
        isBig && alerts.count == 1 ? alerts[0].shortMessage : message
    }

    private var showsView: Bool {
        !(alerts.count == 1 && alerts[0].vehicleID == onScreenLotID)
    }

    /// One line of text and the button beside it when height is short (a phone on its side) or in the
    /// split view's narrow list column. A phone held upright has the width for the roomy layout.
    private var isTight: Bool {
        #if os(iOS)
        if verticalSizeClass == .compact { return true }
        #endif
        return inNarrowColumn
    }

    var body: some View {
        Group {
            if isBig {
                bigContent
            } else {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        // Bigger than the words, so the wiggle reads at a glance.
                        .font(.title3)
                        .padding(.top, isTight ? 0 : 12)
                        .symbolAttention(value: alerts.map(\.id))
                        .accessibilityHidden(true)
                    if isTight {
                        tightContent
                    } else {
                        roomyContent
                    }
                    closeButton
                }
            }
        }
        .foregroundStyle(BlockColor.warnInk)
        .padding(.leading, 14)
        .background(BlockColor.warnFill)
        .overlay(alignment: .bottom) { BlockColor.warnLine.frame(height: 1.5) }
        .accessibilityElement(children: .contain)
        .accessibilityFocused($focused)
        .accessibilityIdentifier("outbid.banner")
        .onAppear { focused = true }
        // A new set of alerts restarts the timer. With VoiceOver on it stays until closed.
        .task(id: alerts.map(\.id)) {
            guard !VoiceOver.isRunning else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { dismiss() }
        }
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss outbid message")
    }

    private var bigContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(shownMessage)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 10)
                .padding(.trailing, 14)
                .accessibilityLabel(message)
            HStack(spacing: 8) {
                if showsView { viewButton.frame(minHeight: 44) }
                Spacer(minLength: 0)
                closeButton
            }
            // The buttons stay a sensible size so the banner stays short.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    private var roomyContent: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if showsView { viewButton.frame(minHeight: 44) }
            }
            .padding(.vertical, 10)
            Spacer(minLength: 0)
        }
    }

    private var tightContent: some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.footnote.weight(.semibold))
                // Two lines at most, until text is enlarged: then it must all show.
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if showsView { viewButton.frame(minHeight: 44).fixedSize() }
        }
        .padding(.vertical, 2)
    }

    private var viewButton: some View {
        Button(action: view) {
            Text(alerts.count == 1 ? "View" : "View my bids").foregroundStyle(BlockColor.warnFill)
        }
        .buttonStyle(.borderedProminent)
        .tint(BlockColor.warnInk)
        .accessibilityLabel(alerts.count == 1 ? "View lot" : "View my bids")
        .accessibilityIdentifier("outbid.view")
    }
}

/// Lets a menu command reach the focused window's reset confirmation.
struct ConfirmResetKey: FocusedValueKey {
    typealias Value = Binding<Bool>
}

extension FocusedValues {
    var confirmingReset: Binding<Bool>? {
        get { self[ConfirmResetKey.self] }
        set { self[ConfirmResetKey.self] = newValue }
    }
}

/// Lets the Auction menu's Bid command reach the focused window's open lot.
struct BidOnSelectedLotKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var bidOnSelectedLot: (() -> Void)? {
        get { self[BidOnSelectedLotKey.self] }
        set { self[BidOnSelectedLotKey.self] = newValue }
    }
}
