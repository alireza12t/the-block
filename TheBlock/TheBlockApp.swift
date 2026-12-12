import SwiftUI

@main
struct TheBlockApp: App {
    @State private var store = AuctionStore.live()
    @State private var commands = ShellCommands()

    init() {
        LaunchConfiguration.current.applyToDefaults()
        ImagePipeline.configureURLCache()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(commands)
                .task { store.start() }
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 720)
        .commands { AppCommands(store: store, shell: commands) }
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
    let shell: ShellCommands
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()
            ForEach(BrowsingView.allCases, id: \.self) { option in
                Toggle(option.title, isOn: Binding(get: { browsingView == option }, set: { _ in browsingView = option }))
            }
        }
        CommandMenu("Auction") {
            Button("Refresh") { Task { await store.refresh() } }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Button("Reset Demo Auctions…") { shell.confirmingReset = true }
        }
    }
}
#endif
