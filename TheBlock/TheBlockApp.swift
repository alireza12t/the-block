import SwiftUI

@main
struct TheBlockApp: App {
    @State private var store = AuctionStore.live()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .task { store.start() }
        }
    }
}
