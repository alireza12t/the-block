import AuctionKit
import SwiftUI

/// What a tap on a lot row does. On iPhone it asks the shell to push the detail; on iPad and Mac the
/// list is a column of the split view and a tap changes the selection.
enum LotListMode {
    case push(open: (Vehicle.ID) -> Void)
    case select(Binding<Vehicle.ID?>)
}

/// The plain list both the inventory and My bids use, and the width the Comfortable photo is sized from.
struct LotList<Content: View>: View {
    let mode: LotListMode
    @Binding var width: CGFloat
    let accessibilityID: String
    @ViewBuilder let content: Content

    var body: some View {
        switch mode {
        case .push:
            look(List { content })
        case .select(let selection):
            look(List(selection: selection) { content })
        }
    }

    private func look(_ list: some View) -> some View {
        list
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(BlockColor.background)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityIdentifier(accessibilityID)
    }
}

/// One lot row in a `LotList`: tappable on iPhone, highlighted when selected on iPad and Mac. It reads
/// its own lot, so a change to another lot doesn't redraw it.
struct LotListRow: View {
    let mode: LotListMode
    let vehicle: Vehicle
    let layout: RowLayout
    let photoSize: CGSize?
    let reloadToken: Int
    /// A short tint after the row moved or joined (the inventory's updates pill).
    var isHighlighted = false

    @Environment(AuctionStore.self) private var store
    @Environment(\.lotZoomNamespace) private var zoomNamespace

    var body: some View {
        let row = LotRow(
            content: LotRowContent(vehicle: vehicle, state: store.state(for: vehicle)),
            layout: layout,
            photoSize: photoSize,
            reloadToken: reloadToken
        )
        Group {
            switch mode {
            case .push(let open):
                Button { open(vehicle.id) } label: { row }
                    .buttonStyle(.plain)
                    .lotZoomSource(id: vehicle.id, in: zoomNamespace)
            case .select:
                row
            }
        }
        .listRowInsets(layout.rowInsets)
        .listRowBackground(background)
        .listRowSeparatorTint(BlockColor.hairline)
    }

    /// The system highlight sits under the row background, so a selected row gets its own tint.
    private var background: Color {
        if case .select(let selection) = mode, selection.wrappedValue == vehicle.id { return BlockColor.accent.opacity(0.18) }
        if isHighlighted { return BlockColor.accent.opacity(0.10) }
        return BlockColor.surface
    }
}

extension EnvironmentValues {
    /// Where a pushed lot zooms from: the row the buyer tapped. One per navigation stack. Nil in the split view.
    @Entry var lotZoomNamespace: Namespace.ID?
}

extension View {
    /// Marks a row as the place its lot's detail grows out of (iPhone, iOS 18 and later).
    @ViewBuilder func lotZoomSource(id: Vehicle.ID, in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
        if let namespace { matchedTransitionSource(id: id, in: namespace) } else { self }
        #else
        self
        #endif
    }

    /// The detail grows out of the tapped row and shrinks back into it on the way back, or with a
    /// swipe down. The system turns the zoom into a crossfade with Reduce Motion on. Off for a lot
    /// that wasn't opened from its row (the outbid banner's View), which gets the plain push.
    @ViewBuilder func lotZoomDestination(id: Vehicle.ID, in namespace: Namespace.ID, enabled: Bool = true) -> some View {
        #if os(iOS)
        if enabled { navigationTransition(.zoom(sourceID: id, in: namespace)) } else { self }
        #else
        self
        #endif
    }
}
