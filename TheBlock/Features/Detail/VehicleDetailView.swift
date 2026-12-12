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

    @Environment(AuctionStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presentedSheet: DetailSheet?
    /// Holds the bid in progress and the result banner, so a result isn't lost if the sheet goes away.
    @State private var bidFlow = BidFlow(minimumSendingTime: LaunchConfiguration.current.sendingTime)

    var body: some View {
        // Not `state(for:)`: its fallback reads the clock, which would redraw this whole screen every second.
        if let state = store.state(forVehicleID: vehicle.id) {
            content(state)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(BlockColor.background)
        }
    }

    private func content(_ state: LotState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !store.isOnline { OfflineBanner().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                DetailPhotoGallery(
                    urls: vehicle.imageURLs,
                    title: DetailCopy.name(of: vehicle),
                    reloadToken: store.isOnline ? 1 : 0
                )
                header
                DetailAuctionCard(vehicle: vehicle, state: state)
                DetailConditionSection(vehicle: vehicle)
                DetailDamageSection(notes: vehicle.damageNotes)
                DetailSpecsSection(vehicle: vehicle)
                DetailSellerSection(vehicle: vehicle)
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(BlockColor.background)
        #if os(iOS)
        // The big title below the photo says it, so the bar stays empty.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #else
        .navigationTitle(DetailCopy.name(of: vehicle))
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let model = BidBarModel.make(state: state, isOnline: store.isOnline, requestInFlight: store.inFlight[vehicle.id] != nil || bidFlow.isSubmitting, resultBannerShowing: bidFlow.banner != nil) {
                DetailBidBar(
                    model: model,
                    onBid: { presentedSheet = .bid },
                    onBuyNow: { presentedSheet = .buyNow }
                )
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let banner = bidFlow.banner {
                BidResultBannerView(banner: banner) { bidFlow.dismissBanner() }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: bidFlow.banner)
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .bid: BidSheet(vehicle: vehicle, flow: bidFlow) { presentedSheet = nil }
            case .buyNow: BuyNowSheet(vehicle: vehicle, flow: bidFlow) { presentedSheet = nil }
            }
        }
        .onChange(of: state) { _, new in bidFlow.reconcile(with: new) }
        .onChange(of: bidFlow.banner) { _, banner in
            if let banner { announce(banner) }
        }
        .sensoryFeedback(trigger: bidFlow.banner) { _, new in
            guard let new else { return nil }
            return new.kind == .success ? .success : .error
        }
    }

    /// One announcement per result. The sheet has just closed, so give VoiceOver a moment to settle.
    private func announce(_ banner: BidResultBanner) {
        let message = banner.message
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            AccessibilityNotification.Announcement(message).post()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lot \(vehicle.lot)")
                .font(.footnote)
                .foregroundStyle(BlockColor.ink2)
            Text(DetailCopy.name(of: vehicle))
                .font(.title.bold())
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
