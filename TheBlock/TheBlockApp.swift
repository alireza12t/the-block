import SwiftUI

@main
struct TheBlockApp: App {
    @State private var store: AuctionStore
    @State private var outbid: OutbidCenter

    init() {
        LaunchConfiguration.current.applyToDefaults()
        let store = AuctionStore.live()
        _store = State(initialValue: store)
        _outbid = State(initialValue: OutbidCenter(store: store))
        ImagePipeline.configureURLCache()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(outbid)
                .task {
                    store.start()
                    outbid.start()
                }
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 720)
        .commands { AppCommands(store: store) }
        #endif

        #if os(macOS)
        Settings {
            SettingsView()
                .environment(store)
        }
        #endif
    }
}

#if os(macOS)
/// Menu bar: View > Comfortable and Compact, and an Auction menu with Refresh and Reset.
struct AppCommands: Commands {
    let store: AuctionStore
    @FocusedBinding(\.confirmingReset) private var confirmingReset
    @FocusedValue(\.bidOnSelectedLot) private var bidOnSelectedLot
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()
            ForEach(BrowsingView.allCases, id: \.self) { option in
                Toggle(option.title, isOn: Binding(get: { browsingView == option }, set: { _ in browsingView = option }))
            }
        }
        CommandMenu("Auction") {
            Button("Bid on Selected Lot") { bidOnSelectedLot?() }
                .keyboardShortcut("b", modifiers: .command)
                .disabled(bidOnSelectedLot == nil)
            Button("Refresh") { Task { await store.refresh() } }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Button("Reset Demo Auctions…") { confirmingReset = true }
                .disabled(confirmingReset == nil)
        }
    }
}
#endif
