#if DEBUG
import AuctionKit
import SwiftUI

extension AuctionStore {
    /// A store for Xcode previews: no waiting on the simulated network, and nothing written to disk.
    static func preview() -> AuctionStore {
        AuctionStore(
            clock: SystemClock(),
            ledgerStore: LedgerStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("preview-ledger.json")),
            network: NetworkMonitor(),
            networkProfile: .instant,
            resetLedger: true,
            ledgerWriter: { _ in }
        )
    }
}

/// Gives a preview its own preview store and outbid center, and starts them.
private struct PreviewEnvironment: ViewModifier {
    @State private var store: AuctionStore
    @State private var outbid: OutbidCenter

    init() {
        let store = AuctionStore.preview()
        _store = State(initialValue: store)
        _outbid = State(initialValue: OutbidCenter(store: store))
    }

    func body(content: Content) -> some View {
        content
            .environment(store)
            .environment(outbid)
            .task {
                store.start()
                outbid.start()
            }
    }
}

extension View {
    func previewEnvironment() -> some View {
        modifier(PreviewEnvironment())
    }
}
#endif
