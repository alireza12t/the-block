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

    @Environment(AuctionStore.self) private var store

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
                Button { open(vehicle.id) } label: { row }.buttonStyle(.plain)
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
        return BlockColor.surface
    }
}
