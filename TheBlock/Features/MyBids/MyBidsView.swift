import AuctionKit
import SwiftUI

/// The lots the buyer bid on or bought, in groups. Rows follow the browsing view and open the
/// detail the same way the inventory does.
struct MyBidsView: View {
    let mode: LotListMode
    let browseInventory: () -> Void

    @Environment(AuctionStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable
    @State private var listWidth: CGFloat = 0
    @State private var photoReloadToken = 0
    @State private var refreshFailed = false

    private var layout: RowLayout { .resolve(browsingView, dynamicType: dynamicType) }

    var body: some View {
        let sections = store.myBidsSections
        return Group {
            if sections.isEmpty {
                empty
            } else {
                list(sections)
            }
        }
        .navigationTitle("My bids")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .offlineBanner(isOnline: store.isOnline, since: store.offlineSince)
        .onChange(of: store.isOnline) { _, online in
            // Photos that failed while offline try again when the connection is back.
            if online { photoReloadToken += 1 }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No bids yet", systemImage: "hammer")
        } description: {
            Text("Bids you place show up here, with winning or outbid at a glance.")
        } actions: {
            Button("Browse inventory", action: browseInventory)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(BlockColor.accent)
        }
        .background(BlockColor.background)
        .accessibilityIdentifier("myBids.empty")
    }

    private func list(_ sections: [MyBidsSection]) -> some View {
        LotList(mode: mode, width: $listWidth, accessibilityID: "myBids.list") { rows(sections) }
            .refreshable {
                await store.refresh()
                refreshFailed = store.refreshError != nil
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                RefreshFailedNotice(isShown: $refreshFailed, isOnline: store.isOnline)
            }
    }

    @ViewBuilder private func rows(_ sections: [MyBidsSection]) -> some View {
        let photoSize = layout.photoSize(listWidth: listWidth)
        ForEach(sections) { section in
            Section {
                ForEach(section.vehicles) { vehicle in
                    LotListRow(mode: mode, vehicle: vehicle, layout: layout, photoSize: photoSize, reloadToken: photoReloadToken)
                }
            } header: {
                Text("\(section.group.title) · \(section.vehicles.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(section.group == .outbid ? BlockColor.warnText : BlockColor.ink2)
                    .textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}
