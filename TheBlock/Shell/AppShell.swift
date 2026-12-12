import AuctionKit
import SwiftUI

enum ShellSection: String, Hashable, CaseIterable, Identifiable {
    case inventory, myBids

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inventory: "Inventory"
        case .myBids: "My bids"
        }
    }

    var symbol: String {
        switch self {
        case .inventory: "car.2"
        case .myBids: "hammer"
        }
    }
}

/// iPhone: tabs. iPad and Mac: sidebar, list and detail. Everything inside is a placeholder until the
/// inventory, detail and My bids tasks replace it.
struct AppShell: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var vehicles: [Vehicle] = []
    @State private var section: ShellSection? = .inventory
    @State private var selectedVehicleID: Vehicle.ID?
    @State private var showSettings = false

    /// Placeholder until the store reports how many bids need attention.
    private let myBidsBadge = 1

    var body: some View {
        Group {
            #if os(macOS)
            splitView
            #else
            if sizeClass == .compact { tabView } else { splitView }
            #endif
        }
        .task { vehicles = (try? VehicleLoader.loadBundled()) ?? [] }
        #if os(iOS)
        .sheet(isPresented: $showSettings) {
            SettingsPlaceholderView(isSheet: true)
        }
        #endif
    }

    // MARK: iPhone

    #if os(iOS)
    private var tabView: some View {
        TabView {
            Tab(ShellSection.inventory.title, systemImage: ShellSection.inventory.symbol) {
                NavigationStack {
                    InventoryPlaceholder(vehicles: vehicles, selection: $selectedVehicleID)
                        .toolbar { settingsButton }
                }
            }
            Tab(ShellSection.myBids.title, systemImage: ShellSection.myBids.symbol) {
                NavigationStack {
                    MyBidsPlaceholder()
                        .toolbar { settingsButton }
                }
            }
            .badge(myBidsBadge)
        }
    }

    @ToolbarContentBuilder
    private var settingsButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Settings", systemImage: "gearshape") { showSettings = true }
        }
    }
    #else
    private var tabView: some View { EmptyView() }
    #endif

    // MARK: iPad and Mac

    private var splitView: some View {
        NavigationSplitView {
            List(ShellSection.allCases, selection: $section) { item in
                Label(item.title, systemImage: item.symbol)
                    .badge(item == .myBids ? myBidsBadge : 0)
                    .tag(item)
            }
            .navigationTitle("The Block")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
            #endif
        } content: {
            Group {
                switch section ?? .inventory {
                case .inventory:
                    InventoryPlaceholder(vehicles: vehicles, selection: $selectedVehicleID)
                case .myBids:
                    MyBidsPlaceholder()
                }
            }
            #if os(iOS)
            .toolbar { settingsButton }
            #endif
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            #endif
        } detail: {
            DetailPlaceholder(vehicle: vehicles.first { $0.id == selectedVehicleID })
        }
        #if os(macOS)
        .frame(minWidth: 960, minHeight: 600)
        #endif
    }
}

#Preview {
    AppShell()
}
