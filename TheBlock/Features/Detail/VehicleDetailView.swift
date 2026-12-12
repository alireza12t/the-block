import AuctionKit
import SwiftUI

/// Which sheet the bid bar opens.
///
/// SEAM FOR TASK 9 (bid and buy now): the bar's buttons only set `presentedSheet`. The `.sheet(item:)`
/// in `VehicleDetailView` shows `DetailSheetPlaceholder` for now. Task 9 replaces that one view with
/// `BidSheet` for `.bid` and `BuyNowSheet` for `.buyNow` (both get `vehicle`), and shows the result
/// banner at the top of this screen. Nothing else in the detail feature needs to change.
enum DetailSheet: String, Identifiable {
    case bid, buyNow
    var id: String { rawValue }
}

/// One car: photos, auction status and price, condition, damage, specs, seller, and the bid bar.
struct VehicleDetailView: View {
    let vehicle: Vehicle

    @Environment(AuctionStore.self) private var store
    @State private var presentedSheet: DetailSheet?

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
            if let model = BidBarModel.make(state: state, isOnline: store.isOnline, requestInFlight: store.inFlight[vehicle.id] != nil) {
                DetailBidBar(
                    model: model,
                    onBid: { presentedSheet = .bid },
                    onBuyNow: { presentedSheet = .buyNow }
                )
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $presentedSheet) { sheet in
            DetailSheetPlaceholder(sheet: sheet, vehicle: vehicle)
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

/// Stands in for the bid and buy now sheets until task 9.
private struct DetailSheetPlaceholder: View {
    let sheet: DetailSheet
    let vehicle: Vehicle
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                sheet == .bid ? "Bid sheet" : "Buy now",
                systemImage: sheet == .bid ? "hammer" : "cart",
                description: Text("Coming in the next step.")
            )
            .navigationTitle(DetailCopy.name(of: vehicle))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 280)
        #endif
        .presentationDetents([.medium])
    }
}
