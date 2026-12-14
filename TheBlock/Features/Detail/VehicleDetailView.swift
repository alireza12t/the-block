import AuctionKit
import SwiftUI

/// Which sheet the bid bar opens. The bar's buttons only set `presentedSheet`; the sheets live in `Features/Bid`.
enum DetailSheet: String, Identifiable {
    case bid, buyNow
    var id: String { rawValue }
}

/// One car: photos, auction status and price, condition, damage, specs, seller, and the bid bar.
struct VehicleDetailView: View {
    let vehicle: Vehicle
    /// The list the lot was opened from, so the same lot in two lists keeps two bid sessions.
    let stack: ShellSection

    @Environment(AuctionStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @State private var contentWidth: CGFloat = 0
    /// Goes up when a car the buyer bid on meets its reserve while this screen shows it, for the haptic.
    @State private var reserveMetCount = 0
    /// The bid in progress, the result banner and the open sheet. Held by the shell, so they survive
    /// the switch between tabs and split view.
    @Environment(DetailSessions.self) private var sessions

    private var session: DetailSession { sessions.session(for: DetailKey(stack: stack, lotID: vehicle.id)) }
    private var bidFlow: BidFlow { session.bidFlow }

    var body: some View {
        // Nil until the lots are loaded: show a spinner rather than a lot the store doesn't list yet.
        if let state = store.state(forVehicleID: vehicle.id) {
            content(state)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(BlockColor.background)
        }
    }

    private func content(_ state: LotState) -> some View {
        @Bindable var session = session
        // When the bid bar already says bidding is paused, the offline banner goes under the auction
        // card, so on a small phone the bar's card never sits on the badge and countdown (QA QM-01).
        let barSaysPaused = !store.isOnline
            && BidBarModel.make(state: state, isOnline: false, requestInFlight: false)?.reason == BidCopy.offlineReason
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !store.isOnline, !barSaysPaused { offlineBanner }
                top(state)
                if barSaysPaused { offlineBanner }
                DetailConditionSection(vehicle: vehicle)
                DetailDamageSection(notes: vehicle.damageNotes)
                DetailSpecsSection(vehicle: vehicle)
                DetailSellerSection(vehicle: vehicle)
            }
            .padding(16)
            .frame(maxWidth: layout == .photoBesideCard ? 960 : 640)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
        .background(BlockColor.background)
        #if os(iOS)
        // The big title below the photo says it, so the bar stays empty.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #else
        .navigationTitle(vehicle.nameWithTrim)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let model = BidBarModel.make(state: state, isOnline: store.isOnline, requestInFlight: bidFlow.isSending(vehicleID: vehicle.id, store: store)) {
                DetailBidBar(
                    model: model,
                    onBid: { session.presentedSheet = .bid },
                    onBuyNow: { session.presentedSheet = .buyNow }
                )
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let banner = bidFlow.banner {
                BidResultBannerView(banner: banner) { bidFlow.dismissBanner() }
                    // A placed bid's banner closes by itself after 3 s. A problem stays until the
                    // buyer closes it, and so does everything while VoiceOver is on, so it can be read.
                    .task(id: banner.id) {
                        guard banner.kind == .success, !voiceOverOn else { return }
                        try? await Task.sleep(for: BidResultBanner.successLifetime)
                        if !Task.isCancelled, bidFlow.banner?.id == banner.id { bidFlow.dismissBanner() }
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: bidFlow.banner)
        .sheet(item: $session.presentedSheet) { sheet in
            switch sheet {
            case .bid: BidSheet(vehicle: vehicle, flow: bidFlow) { session.presentedSheet = nil }
            case .buyNow: BuyNowSheet(vehicle: vehicle, flow: bidFlow) { session.presentedSheet = nil }
            }
        }
        #if os(macOS)
        .focusedSceneValue(\.bidOnSelectedLot, canBid(state) ? { session.presentedSheet = .bid } : nil)
        #endif
        .onChange(of: state) { old, new in
            bidFlow.reconcile(with: new)
            reserveMoment(from: old, to: new)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: reserveMetCount)
        .onDisappear {
            // Gone with a sheet still up means the shell rebuilt this screen: the sheet comes back as it was.
            if session.presentedSheet != nil { bidFlow.keepSheetStateForReappearance() }
        }
        .onChange(of: bidFlow.banner) { _, banner in
            if let banner { announce(banner) }
        }
        .sensoryFeedback(trigger: bidFlow.banner) { _, new in
            // The sheet's button already played the success haptic for a result it showed.
            guard let new, !new.shownInSheet else { return nil }
            return new.kind == .success ? .success : .error
        }
    }

    /// Whether the Auction menu's Bid command works: the bid bar has a Bid button and it is on.
    private func canBid(_ state: LotState) -> Bool {
        // Another sheet (Buy now) already up: the command must not swap it for the bid sheet.
        guard session.presentedSheet == nil else { return false }
        let inFlight = bidFlow.isSending(vehicleID: vehicle.id, store: store)
        guard let model = BidBarModel.make(state: state, isOnline: store.isOnline, requestInFlight: inFlight) else { return false }
        return model.showsBid && model.canBid
    }

    // MARK: Landscape on a phone

    private var offlineBanner: some View {
        OfflineBanner(since: store.offlineSince, bidBarSaysPaused: true)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private enum TopLayout { case stacked, photoBesideCard, shortPhoto }

    /// A phone on its side has about 260 points of height. A full 4:3 photo would fill all of it, so
    /// the photo goes beside the title and price when there is width for it, and gets shorter when not.
    private var layout: TopLayout {
        #if os(iOS)
        guard verticalSizeClass == .compact else { return .stacked }
        return contentWidth >= 560 ? .photoBesideCard : .shortPhoto
        #else
        return .stacked
        #endif
    }

    private func gallery(aspectRatio: CGFloat = 4 / 3) -> some View {
        DetailPhotoGallery(
            urls: vehicle.imageURLs,
            title: vehicle.nameWithTrim,
            paint: vehicle.exteriorColor,
            reloadToken: store.isOnline ? 1 : 0,
            aspectRatio: aspectRatio
        )
    }

    @ViewBuilder private func top(_ state: LotState) -> some View {
        switch layout {
        case .stacked:
            gallery()
            header()
            DetailAuctionCard(vehicle: vehicle, state: state)
        case .shortPhoto:
            gallery(aspectRatio: 2.4)
            header()
            DetailAuctionCard(vehicle: vehicle, state: state)
        case .photoBesideCard:
            HStack(alignment: .top, spacing: 16) {
                gallery().frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 10) {
                    header(smaller: true)
                    DetailAuctionCard(vehicle: vehicle, state: state)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The reserve was just met on a car the buyer bid on: one light haptic and one announcement.
    /// The buyer's own bid already says it in its result, so this is for a change they didn't send.
    private func reserveMoment(from old: LotState, to new: LotState) {
        guard ReserveLock.isMetMoment(from: old, to: new), !bidFlow.isSubmitting else { return }
        reserveMetCount += 1
        AccessibilityNotification.Announcement(ReserveLock.metAnnouncement).post()
    }

    /// One announcement per result. The sheet has just closed, so give VoiceOver a moment to settle.
    private func announce(_ banner: BidResultBanner) {
        let message = banner.message
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            AccessibilityNotification.Announcement(message).post()
        }
    }

    private func header(smaller: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lot \(vehicle.lot)")
                .font(.footnote)
                .foregroundStyle(BlockColor.ink2)
            Text(vehicle.nameWithTrim)
                .font(smaller ? .title2.bold() : .title.bold())
                .foregroundStyle(BlockColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(DetailCopy.subtitle(of: vehicle))
                .font(.subheadline)
                .foregroundStyle(BlockColor.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
