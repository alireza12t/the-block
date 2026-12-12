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

/// iPhone: tabs. iPad and Mac: sidebar, list and detail. This is also the one place that takes the
/// store's events, so an outbid is shown once.
struct AppShell: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(AuctionStore.self) private var store
    @Environment(ShellCommands.self) private var commands
    @State private var section: ShellSection? = .inventory
    @State private var selectedVehicleID: Vehicle.ID?
    /// iPhone: the lots pushed on top of the inventory and My bids.
    @State private var inventoryPath: [Vehicle.ID] = []
    @State private var myBidsPath: [Vehicle.ID] = []
    @State private var showSettings = false
    @State private var outbidAlert: OutbidAlert?
    @State private var alertsShown = 0

    private var myBidsBadge: Int { store.outbidCount }

    private var usesTabs: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            #if os(macOS)
            splitView
            #else
            if sizeClass == .compact { tabView } else { splitView }
            #endif
        }
        .onChange(of: store.isOnline) { _, online in announceConnection(online) }
        .task { if !store.isOnline { announceConnection(false) } }
        .onChange(of: store.events) { _, events in if !events.isEmpty { handle(store.drainEvents()) } }
        .task { handle(store.drainEvents()) }
        .overlay(alignment: .top) { outbidOverlay }
        .sensoryFeedback(.warning, trigger: alertsShown)
        .resetDemoConfirmation(isPresented: Bindable(commands).confirmingReset, store: store)
        #if os(iOS)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        #endif
    }

    // MARK: Events

    /// Takes what the store reports. An outbid shows a banner and is announced; a lot the buyer was
    /// in ending is only announced.
    private func handle(_ events: [AuctionEvent]) {
        for event in events {
            switch event {
            case .outbid(let id, let bid):
                guard let vehicle = store.vehicle(withID: id) else { continue }
                let alert = OutbidAlert.make(vehicle: vehicle, currentBid: bid)
                outbidAlert = alert
                alertsShown += 1
                AccessibilityNotification.Announcement(alert.message).post()
            case .phaseChanged(let id, _, .ended(let outcome)):
                guard let vehicle = store.vehicle(withID: id),
                      let message = EndedAnnouncement.message(vehicle: vehicle, outcome: outcome) else { continue }
                AccessibilityNotification.Announcement(message).post()
            case .phaseChanged:
                break
            }
        }
    }

    @ViewBuilder private var outbidOverlay: some View {
        // Gone as soon as the buyer is back in the lead.
        if let alert = outbidAlert, store.state(forVehicleID: alert.vehicleID)?.leader != .buyer {
            OutbidBanner(alert: alert) {
                outbidAlert = nil
                open(alert.vehicleID)
            } dismiss: {
                outbidAlert = nil
            }
            .transition(.opacity)
        }
    }

    /// Opens a lot where the buyer is: on top of the current tab on iPhone, in the detail column elsewhere.
    private func open(_ id: Vehicle.ID) {
        if usesTabs {
            if section == .myBids {
                if myBidsPath.last != id { myBidsPath.append(id) }
            } else {
                section = .inventory
                if inventoryPath.last != id { inventoryPath.append(id) }
            }
        } else {
            selectedVehicleID = id
        }
    }

    /// Tells VoiceOver once when the connection drops or comes back. It lives here, not in the banner,
    /// so two screens showing the banner never say it twice.
    private func announceConnection(_ online: Bool) {
        AccessibilityNotification.Announcement(online ? OfflineBanner.backOnlineMessage : OfflineBanner.message).post()
    }

    // MARK: iPhone

    #if os(iOS)
    private var tabView: some View {
        TabView(selection: Binding(get: { section ?? .inventory }, set: { section = $0 })) {
            Tab(ShellSection.inventory.title, systemImage: ShellSection.inventory.symbol, value: ShellSection.inventory) {
                NavigationStack(path: $inventoryPath) {
                    InventoryView(mode: .push(open: { id in if inventoryPath.last != id { inventoryPath.append(id) } }))
                        .toolbar { settingsButton }
                        .navigationDestination(for: Vehicle.ID.self) { id in
                            DetailPlaceholder(vehicle: store.vehicle(withID: id))
                        }
                }
            }
            Tab(ShellSection.myBids.title, systemImage: ShellSection.myBids.symbol, value: ShellSection.myBids) {
                NavigationStack(path: $myBidsPath) {
                    MyBidsView(
                        mode: .push(open: { id in if myBidsPath.last != id { myBidsPath.append(id) } }),
                        browseInventory: { section = .inventory }
                    )
                    .toolbar { settingsButton }
                    .navigationDestination(for: Vehicle.ID.self) { id in
                        DetailPlaceholder(vehicle: store.vehicle(withID: id))
                    }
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
                    InventoryView(mode: .select($selectedVehicleID))
                case .myBids:
                    MyBidsView(mode: .select($selectedVehicleID), browseInventory: { section = .inventory })
                }
            }
            #if os(iOS)
            .toolbar { settingsButton }
            #endif
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            #endif
        } detail: {
            DetailPlaceholder(vehicle: selectedVehicleID.flatMap { store.vehicle(withID: $0) })
        }
        #if os(macOS)
        .frame(minWidth: 960, minHeight: 600)
        #endif
    }
}

#Preview {
    AppShell().environment(AuctionStore.live()).environment(ShellCommands())
}
