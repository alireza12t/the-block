import AuctionKit
import SwiftUI

/// Full-screen message when the first load failed.
struct LoadFailedView: View {
    let error: AuctionServiceError
    let retry: () async -> Void
    @State private var isRetrying = false

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load auctions", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button {
                isRetrying = true
                Task {
                    await retry()
                    isRetrying = false
                }
            } label: {
                if isRetrying { ProgressView() } else { Text("Retry") }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(BlockColor.accent)
            .disabled(isRetrying)
        }
        .background(BlockColor.background)
    }

    private var message: String {
        error == .offline
            ? "You're offline. Connect and try again."
            : "The auction server didn't answer. Check your connection and try again."
    }
}

/// Nothing in this segment. Says why, and points to the other segments that have cars.
struct EmptyResultsView: View {
    let query: InventoryQuery
    let counts: [AuctionPhase: Int]
    let showSegment: (AuctionPhase) -> Void
    let clear: () -> Void

    private var phase: AuctionPhase { query.phase ?? .live }
    private var isNarrowed: Bool { !query.searchText.isEmpty || query.activeFilterCount > 0 }

    var body: some View {
        ContentUnavailableView {
            Label(isNarrowed ? "No matches" : "No \(phase.title.lowercased()) auctions", systemImage: "magnifyingglass")
        } description: {
            Text(description)
        } actions: {
            ForEach([AuctionPhase.live, .upcoming, .ended].filter { $0 != phase && (counts[$0] ?? 0) > 0 }, id: \.self) { other in
                Button("Show \(other.title) (\(counts[other] ?? 0))") { showSegment(other) }
                    .buttonStyle(.bordered)
            }
            if isNarrowed {
                Button("Clear search and filters", action: clear)
                    .buttonStyle(.borderedProminent)
                    .tint(BlockColor.accent)
            }
        }
        .background(BlockColor.background)
    }

    private var description: String {
        let list = phase.title.lowercased()
        if !query.searchText.isEmpty {
            return "No \(list) vehicles fit \"\(query.searchText)\"\(query.activeFilterCount > 0 ? " with these filters" : "")."
        }
        if query.activeFilterCount > 0 { return "No \(list) vehicles fit these filters." }
        return "There are none here right now."
    }
}
