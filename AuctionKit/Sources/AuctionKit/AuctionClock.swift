import Foundation
import Synchronization

/// Where the app gets the time from, and how it waits. Everything that decides what a lot shows
/// (the tick, lot state, the simulated network's delays) goes through it, so tests and UI tests can
/// freeze or skip time. A few UI timers use real time on purpose and never touch lot state: the
/// "Placing bid" hold, the outbid banner's auto dismiss, the VoiceOver announcement delay on the
/// detail screen, and the "Copied" label after copying a VIN.
public protocol AuctionClock: Sendable {
    var now: Date { get }
    func sleep(for seconds: TimeInterval) async throws
}

/// The real time.
public struct SystemClock: AuctionClock {
    public init() {}

    public var now: Date { Date() }

    public func sleep(for seconds: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }
}

/// `now` never moves (`-fixedNow`, for screenshots and UI tests). Sleeping still takes real time,
/// so the simulated network delays and the once-a-second tick behave as usual.
public struct FixedClock: AuctionClock {
    public let now: Date

    public init(_ now: Date) {
        self.now = now
    }

    public func sleep(for seconds: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }
}

/// A clock for tests and previews. `sleep` returns at once, but it moves `now` forward by the
/// time it was asked to wait and remembers each wait, so a test can check how long a request
/// "took" and what the world looked like when it arrived.
public final class ManualClock: AuctionClock {
    private struct State {
        var now: Date
        var sleeps: [TimeInterval] = []
    }

    private let state: Mutex<State>

    public init(now: Date) {
        state = Mutex(State(now: now))
    }

    public var now: Date {
        state.withLock { $0.now }
    }

    /// Every wait asked of this clock, in order.
    public var sleeps: [TimeInterval] {
        state.withLock { $0.sleeps }
    }

    public func advance(by seconds: TimeInterval) {
        state.withLock { $0.now = $0.now.addingTimeInterval(seconds) }
    }

    public func set(_ date: Date) {
        state.withLock { $0.now = date }
    }

    public func sleep(for seconds: TimeInterval) async throws {
        try Task.checkCancellation()
        state.withLock {
            $0.sleeps.append(seconds)
            $0.now = $0.now.addingTimeInterval(seconds)
        }
        // Give other tasks a turn, so a loop that sleeps on this clock can't hog its thread.
        await Task.yield()
    }
}
