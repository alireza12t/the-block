import AuctionKit
import SwiftUI

extension NetworkProfile {
    /// The profiles Settings offers. Instant is for tests and demos of the code, so it is debug only.
    static var choices: [NetworkProfile] {
        #if DEBUG
        [.realistic, .fast, .unreliable, .instant]
        #else
        [.realistic, .fast, .unreliable]
        #endif
    }

    var title: String {
        switch self {
        case .realistic: "Realistic"
        case .fast: "Fast"
        case .unreliable: "Unreliable"
        case .instant: "Instant"
        }
    }

    /// One line on what the profile does.
    var summary: String {
        switch self {
        case .realistic: "Short waits and an occasional failure, like a real connection."
        case .fast: "Very short waits and no failures. Good for a quick demo."
        case .unreliable: "About one request in three fails, to show the error screens."
        case .instant: "No waiting and no failures. For testing."
        }
    }
}

/// Asks before wiping the demo. Used by Settings and the Mac menu.
extension View {
    /// `onFailure` runs when the reset couldn't be saved (nothing changed, and `store.notice` says so).
    func resetDemoConfirmation(isPresented: Binding<Bool>, store: AuctionStore, onFailure: @escaping @MainActor () -> Void = {}) -> some View {
        confirmationDialog("Reset demo auctions?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Reset demo auctions", role: .destructive) {
                Task { if !(await store.resetDemo()) { onFailure() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every auction restarts from now, your bids are cleared and the simulated network goes back to its default. This can't be undone.")
        }
    }
}

struct SettingsView: View {
    @Environment(AuctionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable
    @AppStorage(WelcomeSetting.storageKey) private var hasSeenWelcome = false
    @State private var confirmingReset = false
    /// The rival setting the buyer just picked, waiting for them to confirm the restart.
    @State private var pendingRival: Bool?
    /// A restart couldn't be saved. The inventory's notice sits under this sheet, so say it here too.
    @State private var restartFailed = false

    var body: some View {
        #if os(iOS)
        NavigationStack {
            form
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        #else
        form
            .frame(width: 480)
            .frame(minHeight: 360, idealHeight: 640)
        #endif
    }

    private var form: some View {
        @Bindable var store = store
        return Form {
            Section {
                Picker("Browsing view", selection: $browsingView) {
                    ForEach(BrowsingView.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("settings.browsingView")
            } header: {
                Text("Browsing view")
            } footer: {
                Text("Comfortable shows bigger rows with every term spelled out. Compact fits more cars on screen. Bidding is the same in both.")
            }

            Section {
                Picker("Network", selection: $store.networkProfile) {
                    ForEach(NetworkProfile.choices, id: \.self) { profile in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.title)
                            Text(profile.summary).font(.subheadline).foregroundStyle(BlockColor.ink2)
                        }
                        .tag(profile)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("settings.network")
            } header: {
                Text("Simulated network")
            } footer: {
                Text("There is no real server. This sets how the pretend one behaves when you load cars or bid.")
            }

            Section {
                // The toggle only asks. The store changes when the buyer confirms the restart.
                Toggle("Other bidders", isOn: Binding(get: { store.rivalEnabled }, set: { pendingRival = $0 }))
                    .accessibilityIdentifier("settings.rival")
            } footer: {
                Text("When on, simulated dealers answer some of your bids, so you can be outbid. Turn it off to bid with nobody answering.")
            }

            Section {
                Button("Reset demo auctions…", role: .destructive) { confirmingReset = true }
                    .accessibilityIdentifier("settings.reset")
                Button("Show welcome screen again") {
                    hasSeenWelcome = false
                    dismiss()
                }
                .accessibilityIdentifier("settings.showWelcome")
            } header: {
                Text("Demo")
            } footer: {
                Text("Reset restarts every auction from now, clears your bids and sets the simulated network back to its default. It asks first.")
            }

            #if DEBUG
            Section {
                Toggle("Fail the next request", isOn: $store.failsNextRequest)
                    .accessibilityIdentifier("settings.failNext")
                Toggle("Simulate offline", isOn: $store.simulatesOffline)
                    .accessibilityIdentifier("settings.simulateOffline")
            } header: {
                Text("Testing")
            } footer: {
                Text("Fail the next request makes your next bid or Buy now fail with a network error, then switches itself off. Simulate offline shows the offline banner and pauses bidding. Neither touches the real network, and neither is in release builds.")
            }
            #endif

            Section("About") {
                LabeledContent("The Block", value: "Version \(Self.version)")
                    .accessibilityElement(children: .combine)
            }
        }
        .formStyle(.grouped)
        .resetDemoConfirmation(isPresented: $confirmingReset, store: store) { restartFailed = true }
        .alert("Couldn't restart", isPresented: $restartFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(AuctionStore.restartFailedMessage)
        }
        // An alert, not a confirmationDialog: on iOS 26 a dialog drops its Cancel button, which leaves
        // VoiceOver and keyboard users no explicit way out. An alert always shows Cancel.
        .alert(
            "Restart demo auctions?",
            isPresented: Binding(get: { pendingRival != nil }, set: { if !$0 { pendingRival = nil } }),
            presenting: pendingRival
        ) { rival in
            Button("Restart", role: .destructive) {
                Task {
                    if !(await store.resetDemo(rivalEnabled: rival)) { restartFailed = true }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Turning other bidders on or off restarts the demo auctions and clears your bids.")
        }
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
}

#if DEBUG
#Preview {
    SettingsView().previewEnvironment()
}
#endif
