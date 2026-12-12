import SwiftUI

@main
struct TheBlockApp: App {
    @State private var store = AuctionStore.live()

    init() {
        ImagePipeline.configureURLCache()
    }

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environment(store)
                .task { store.start() }
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 720)
        #endif

        #if os(macOS)
        Settings {
            SettingsPlaceholderView()
        }
        #endif
    }
}
