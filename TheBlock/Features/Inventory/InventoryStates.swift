import AuctionKit
import SwiftUI

/// When a failed first load tries again by itself: 2, 4, 8 and 16 seconds after each failure, then
/// it waits for the buyer. Pure, so tests can check the steps.
enum RetryBackoff {
    static let automaticTries = 4

    /// Seconds to wait after the `failures`th failure in a row, or nil once it has tried enough.
    static func delay(afterFailures failures: Int) -> Int? {
        guard failures >= 1, failures <= automaticTries else { return nil }
        return 1 << failures
    }
}

/// Full-screen message when the first load failed. It shows the wait before the next try instead of
/// a spinner: a small ring and "Retrying in 4 s", with Retry now always there. With Reduce Motion
/// the ring goes and the text count stays.
struct LoadFailedView: View {
    let error: AuctionServiceError
    /// Failed first loads in a row, this one included.
    var failures = 1
    var retriesByItself = true
    let retry: () async -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRetrying = false
    @State private var secondsLeft: Int?

    private var wait: Int? { retriesByItself ? RetryBackoff.delay(afterFailures: failures) : nil }

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load auctions", systemImage: "wifi.exclamationmark")
        } description: {
            VStack(spacing: 12) {
                Text(message)
                if let secondsLeft, let wait, !isRetrying {
                    HStack(spacing: 8) {
                        if !reduceMotion {
                            RetryRing(fraction: Double(secondsLeft) / Double(wait))
                                .frame(width: 18, height: 18)
                        }
                        Text("Retrying in \(secondsLeft) s")
                            .monospacedDigit()
                            .accessibilityLabel("Retrying in \(secondsLeft) seconds")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BlockColor.ink)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("inventory.retryCountdown")
                } else if wait == nil, retriesByItself, !isRetrying {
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

    private func countDown() async {
        guard let wait else { secondsLeft = nil; return }
        for left in stride(from: wait, to: 0, by: -1) {
            secondsLeft = left
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
        secondsLeft = nil
        await retryNow()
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
                .animation(.linear(duration: 1), value: fraction)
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
