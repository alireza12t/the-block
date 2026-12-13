import AuctionKit
import SwiftUI

/// Full-screen message when the first load failed. It shows the wait before the next try instead of
/// a spinner: a small ring and "Retrying in 4 s", with Retry now always there. The store owns the
/// wait and the try (see `AuctionStore.autoRetry`); this view only counts down, so it going away never
/// cancels a request. With Reduce Motion the ring goes and the text count stays.
struct LoadFailedView: View {
    let error: AuctionServiceError
    /// The store's scheduled wait in seconds, or nil when no automatic try is coming.
    let retryDelay: Int?
    /// Failed first loads in a row, so each new wait restarts the count.
    let failures: Int
    /// True when the store tries by itself at all, so "it stopped trying" is only said when it did.
    let retriesByItself: Bool
    let retry: () async -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRetrying = false
    @State private var secondsLeft: Int?

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load auctions", systemImage: "wifi.exclamationmark")
        } description: {
            VStack(spacing: 12) {
                Text(message)
                if let retryDelay, let secondsLeft, !isRetrying {
                    HStack(spacing: 8) {
                        if !reduceMotion {
                            RetryRing(fraction: Double(secondsLeft) / Double(retryDelay))
                                .frame(width: 18, height: 18)
                        }
                        Text(secondsLeft > 0 ? "Retrying in \(secondsLeft) s" : "Retrying…")
                            .monospacedDigit()
                            .accessibilityLabel(secondsLeft > 1 ? "Retrying in \(secondsLeft) seconds" : secondsLeft == 1 ? "Retrying in 1 second" : "Retrying")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BlockColor.ink)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("inventory.retryCountdown")
                } else if retryDelay == nil, retriesByItself, failures > RetryBackoff.automaticTries, !isRetrying {
                    Text("It stopped trying by itself.")
                        .font(.subheadline)
                }
            }
        } actions: {
            Button {
                Task { await retryNow() }
            } label: {
                if isRetrying { ProgressView() } else { Text("Retry now") }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(BlockColor.accent)
            .disabled(isRetrying)
            .accessibilityIdentifier("inventory.retry")
        }
        .background(BlockColor.background)
        .task(id: failures) { await countDown() }
    }

    /// Display only: the store does the real wait on its own clock.
    private func countDown() async {
        guard let retryDelay else { secondsLeft = nil; return }
        for left in stride(from: retryDelay, through: 0, by: -1) {
            secondsLeft = left
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
    }

    private func retryNow() async {
        guard !isRetrying else { return }
        isRetrying = true
        await retry()
        isRetrying = false
    }

    private var message: String {
        error == .offline
            ? "You're offline. Connect and try again."
            : "The auction server didn't answer. Check your connection and try again."
    }
}

/// The time to the next try, as a ring that empties. Hidden from VoiceOver: the text says it.
private struct RetryRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(BlockColor.hairline, lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(BlockColor.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Motion.clockStep, value: fraction)
        }
        .accessibilityHidden(true)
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
            Label(isNarrowed ? "No matches" : "No \(phase.title.lowercased()) auctions", systemImage: "parkingsign.circle")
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
        let filters = query.activeFilterCount == 1 ? "1 filter" : "\(query.activeFilterCount) filters"
        if !query.searchText.isEmpty {
            return "No \(list) vehicles fit \"\(query.searchText)\"\(query.activeFilterCount > 0 ? " with \(filters)" : "")."
        }
        if query.activeFilterCount > 0 { return "No \(list) vehicles fit \(query.activeFilterCount == 1 ? "this filter" : "these \(filters)")." }
        return "There are none here right now."
    }
}
