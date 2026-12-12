import AuctionKit
import SwiftUI

/// The lots the buyer bid on or bought, in groups. Rows follow the browsing view and open the
/// detail the same way the inventory does.
struct MyBidsView: View {
    let mode: InventoryView.Mode
    let browseInventory: () -> Void

    @Environment(AuctionStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable
    @State private var listWidth: CGFloat = 0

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
        .offlineBanner(isOnline: store.isOnline)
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

    @ViewBuilder private func list(_ sections: [MyBidsSection]) -> some View {
        switch mode {
        case .push:
            List { rows(sections) }.modifier(MyBidsListLook(width: $listWidth))
        case .select(let selection):
            List(selection: selection) { rows(sections) }.modifier(MyBidsListLook(width: $listWidth))
        }
    }

    @ViewBuilder private func rows(_ sections: [MyBidsSection]) -> some View {
        let photoSize = layout.photoSize(listWidth: listWidth)
        ForEach(sections) { section in
            Section {
                ForEach(section.vehicles) { vehicle in
                    let row = LotRow(
                        content: LotRowContent(vehicle: vehicle, state: store.state(for: vehicle)),
                        layout: layout,
                        photoSize: photoSize
                    )
                    Group {
                        switch mode {
                        case .push(let open):
                            Button { open(vehicle.id) } label: { row }.buttonStyle(.plain)
                        case .select:
                            row
                        }
                    }
                    .listRowInsets(layout.rowInsets)
                    .listRowBackground(rowBackground(for: vehicle.id))
                    .listRowSeparatorTint(BlockColor.hairline)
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

    private func rowBackground(for id: Vehicle.ID) -> Color {
        if case .select(let selection) = mode, selection.wrappedValue == id { return BlockColor.accent.opacity(0.18) }
        return BlockColor.surface
    }
}

private struct MyBidsListLook: ViewModifier {
    @Binding var width: CGFloat

    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(BlockColor.background)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .refreshable { await store.refresh() }
            .accessibilityIdentifier("myBids.list")
    }

    @Environment(AuctionStore.self) private var store
}
