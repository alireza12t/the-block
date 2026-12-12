import SwiftUI

/// The welcome screen the first time, the app after it. `-skipOnboarding` skips the welcome for tests.
struct RootView: View {
    @AppStorage(WelcomeSetting.storageKey) private var hasSeenWelcome = false

    var body: some View {
        if hasSeenWelcome || LaunchConfiguration.current.skipOnboarding {
            AppShell()
        } else {
            WelcomeView()
        }
    }
}
