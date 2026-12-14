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

/// iPhone: tabs. iPad: list and detail, with the Inventory / My bids switch in the list column. Mac: sidebar, list and detail. This is also the one place that takes the
/// store's events, so an outbid is shown once.
struct AppShell: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(AuctionStore.self) private var store
    @Environment(OutbidCenter.self) private var outbid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    #endif
    @State private var section: ShellSection? = .inventory
    @State private var selectedVehicleID: Vehicle.ID?
    /// iPhone: the lots pushed on top of the inventory and My bids.
    @State private var inventoryPath: [Vehicle.ID] = []
    @State private var myBidsPath: [Vehicle.ID] = []
    /// Lots the outbid banner opened. They push without the zoom: their row may be off screen, or
    /// under another lot's detail, and the zoom would grow out of the wrong place. A row tap on the
    /// lot clears it. It is not pruned on pop, so the detail on its way out keeps its transition.
    @State private var openedFromBanner: Set<Vehicle.ID> = []
    @State private var showSettings = false
    /// iPad: the list and the detail both show from the start, whatever the size or turn.
    @State private var columnVisibility = NavigationSplitViewVisibility.doubleColumn
    /// The inventory's search, filters and Filters sheet, kept here so turning a Pro Max on its side
    /// (tabs to split view) doesn't wipe them.
    @State private var inventoryQuery = InventoryQuery(phase: .live)
    @State private var showFilters = false
    /// Each open lot's bid sheet and amount, kept here for the same reason.
    @State private var detailSessions = DetailSessions()
    @State private var confirmingReset = false
    /// Where a pushed lot zooms from, one per stack (iPhone).
    @Namespace private var inventoryZoom
    @Namespace private var myBidsZoom

    private var myBidsBadge: Int { store.outbidCount }

    private var usesTabs: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    /// With two Mac windows only the one in front shows the banner.
    private var showsBanner: Bool {
        #if os(macOS)
        activeState != .inactive
        #else
        true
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
        .sensoryFeedback(.warning, trigger: outbid.shownCount)
        .resetDemoConfirmation(isPresented: $confirmingReset, store: store)
        .focusedSceneValue(\.confirmingReset, $confirmingReset)
        .onChange(of: usesTabs) { _, tabs in carrySelection(toTabs: tabs) }
        .environment(detailSessions)
        .onChange(of: inventoryPath) { _, _ in pruneDetailSessions() }
        .onChange(of: myBidsPath) { _, _ in pruneDetailSessions() }
        .onChange(of: selectedVehicleID) { _, _ in pruneDetailSessions() }
        .onChange(of: section) { _, _ in pruneDetailSessions() }
        #if os(iOS)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        #endif
    }

    /// The outbid banner goes inside each screen, under the navigation bar, so it never covers it.
    @ViewBuilder private func banner(onScreen lotID: Vehicle.ID?, inNarrowColumn: Bool) -> some View {
        let alerts = showsBanner ? outbid.alerts : []
        if !alerts.isEmpty {
            OutbidBanner(alerts: alerts, onScreenLotID: lotID, inNarrowColumn: inNarrowColumn) {
                outbid.dismissAll()
                if alerts.count == 1 {
                    openedFromBanner.insert(alerts[0].vehicleID)
                    open(alerts[0].vehicleID)
                } else {
                    openMyBids()
                }
            } dismiss: {
                outbid.dismissAll()
            }
            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        }
    }

    /// `onScreen` is the lot this screen already shows, so its banner skips the View button.
    /// `inNarrowColumn` is the split view's list column, where the banner uses its one-line form.
    /// `isShown` is false for the detail column while the list column (which shows the banner) is open.
    private func withBanner<Content: View>(_ content: Content, onScreen lotID: Vehicle.ID? = nil, inNarrowColumn: Bool = false, isShown: Bool = true) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { if isShown { banner(onScreen: lotID, inNarrowColumn: inNarrowColumn) } }
            .animation(reduceMotion ? nil : .default, value: outbid.alerts.map(\.id))
    }

    private var selection: ShellSelection {
        get { ShellSelection(section: section, selectedID: selectedVehicleID, inventoryPath: inventoryPath, myBidsPath: myBidsPath) }
        nonmutating set {
            selectedVehicleID = newValue.selectedID
            inventoryPath = newValue.inventoryPath
            myBidsPath = newValue.myBidsPath
        }
    }

    /// Keeps the open lot when a window changes between tabs and split view (an iPad, or a Pro Max turning).
    private func carrySelection(toTabs tabs: Bool) {
        var carried = selection
        carried.carry(toTabs: tabs)
        selection = carried
    }

    /// A screen that is no longer open gets a fresh one next time.
    private func pruneDetailSessions() {
        detailSessions.prune(keeping: selection.openKeys)
    }

    private func openMyBids() {
        section = .myBids
        #if os(iOS)
        // The list column has to show, or My bids would open on an empty detail with no way in.
        columnVisibility = .doubleColumn
        #endif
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

    /// A row tap: the detail zooms out of that row.
    private func pushFromRow(_ id: Vehicle.ID, onto path: inout [Vehicle.ID]) {
        openedFromBanner.remove(id)
        if path.last != id { path.append(id) }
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
                    withBanner(InventoryView(mode: .push(open: { id in pushFromRow(id, onto: &inventoryPath) }), query: $inventoryQuery, showFilters: $showFilters))
                        .toolbar { settingsButton }
                        // The lot screen hides the tab bar. Ask for it back on the list, because a
                        // zoom back (or a swipe that lands it) can otherwise leave it hidden.
                        .toolbar(.visible, for: .tabBar)
                        .navigationDestination(for: Vehicle.ID.self) { id in
                            withBanner(VehicleDetailHost(vehicle: store.vehicle(withID: id), stack: .inventory), onScreen: id)
                                .lotZoomDestination(id: id, in: inventoryZoom, enabled: !openedFromBanner.contains(id))
                        }
                }
                .environment(\.lotZoomNamespace, inventoryZoom)
            }
            Tab(ShellSection.myBids.title, systemImage: ShellSection.myBids.symbol, value: ShellSection.myBids) {
                NavigationStack(path: $myBidsPath) {
                    withBanner(MyBidsView(
                        mode: .push(open: { id in pushFromRow(id, onto: &myBidsPath) }),
                        browseInventory: { section = .inventory }
                    ))
                    .toolbar { settingsButton }
                    .toolbar(.visible, for: .tabBar)
                    .navigationDestination(for: Vehicle.ID.self) { id in
                        withBanner(VehicleDetailHost(vehicle: store.vehicle(withID: id), stack: .myBids), onScreen: id)
                            .lotZoomDestination(id: id, in: myBidsZoom, enabled: !openedFromBanner.contains(id))
                    }
                }
                .environment(\.lotZoomNamespace, myBidsZoom)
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
    #endif

    // MARK: iPad and Mac

    /// The list column: Inventory or My bids, with the outbid banner on top.
    private var listColumn: some View {
        withBanner(Group {
            switch section ?? .inventory {
            case .inventory:
                InventoryView(mode: .select($selectedVehicleID), query: $inventoryQuery, showFilters: $showFilters)
            case .myBids:
                MyBidsView(mode: .select($selectedVehicleID), browseInventory: { section = .inventory })
            }
        }, onScreen: selectedVehicleID, inNarrowColumn: true)
    }

    private var detailColumn: some View {
        VehicleDetailHost(vehicle: selectedVehicleID.flatMap { store.vehicle(withID: $0) }, stack: section ?? .inventory)
    }

    /// A lot from another list must not stay open in the detail column after the switch.
    private func clearSelectionOnSectionChange() {
        selectedVehicleID = nil
    }

    #if os(macOS)
    /// The Mac keeps the sidebar: sidebar, list and detail.
    private var splitView: some View {
        NavigationSplitView {
            List(ShellSection.allCases, selection: $section) { item in
                Label(item.title, systemImage: item.symbol)
                    .badge(item == .myBids ? myBidsBadge : 0)
                    .tag(item)
            }
            .navigationTitle("The Block")
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } content: {
            listColumn
                .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
        } detail: {
            detailColumn
        }
        .frame(minWidth: 960, minHeight: 600)
        .onChange(of: section) { _, _ in clearSelectionOnSectionChange() }
    }
    #else
    /// The list is open on launch, in every size and turn. The section switch is in the list column's
    /// bar, so My bids is one tap away and its count is always in view. There is no sidebar to hide it.
    private var splitView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            listColumn
                .toolbar {
                    ToolbarItem(placement: .principal) { sectionPicker }
                    settingsButton
                }
                .navigationSplitViewColumnWidth(min: 340, ideal: 400, max: 460)
        } detail: {
            // With the list hidden the detail is all there is, so it carries the banner and the My bids badge.
            withBanner(detailColumn, onScreen: selectedVehicleID, isShown: listIsHidden)
                .toolbar {
                    if listIsHidden {
                        ToolbarItemGroup(placement: .primaryAction) {
                            myBidsShortcut
                            Button("Settings", systemImage: "gearshape") { showSettings = true }
                        }
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: section) { _, _ in clearSelectionOnSectionChange() }
    }

    private var listIsHidden: Bool { columnVisibility == .detailOnly }

    private var sectionPicker: some View {
        Picker("Section", selection: Binding(get: { section ?? .inventory }, set: { section = $0 })) {
            Text(ShellSection.inventory.title).tag(ShellSection.inventory)
            Text(myBidsBadge > 0 ? "\(ShellSection.myBids.title) \(myBidsBadge)" : ShellSection.myBids.title)
                .accessibilityLabel(myBidsBadge > 0 ? "My bids, \(myBidsBadge) outbid" : "My bids")
                .tag(ShellSection.myBids)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("shell.sections")
    }

    /// In the detail column while the list is hidden: one tap to My bids, with the outbid count in its label.
    private var myBidsShortcut: some View {
        Button {
            section = .myBids
            columnVisibility = .doubleColumn
        } label: {
            // Built by hand because a toolbar button drops a Label's title on iPad.
            HStack(spacing: 6) {
                Image(systemName: ShellSection.myBids.symbol)
                Text(myBidsBadge > 0 ? "\(ShellSection.myBids.title) \(myBidsBadge)" : ShellSection.myBids.title)
            }
        }
        .accessibilityLabel(myBidsBadge > 0 ? "My bids, \(myBidsBadge) outbid" : "My bids")
        .accessibilityIdentifier("shell.myBids")
    }
    #endif
}

#if DEBUG
#Preview {
    AppShell().previewEnvironment()
}
#endif
