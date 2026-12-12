import SwiftUI

@main
struct TheBlockApp: App {
    init() {
        ImagePipeline.configureURLCache()
    }

    var body: some Scene {
        WindowGroup {
            AppShell()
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
