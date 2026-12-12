import Foundation

/// How the fake network behaves. Realistic is the default, Fast is for demos, Unreliable shows
/// the error states, and Instant (no delay, no failures) is for tests and UI tests.
public enum NetworkProfile: String, CaseIterable, Sendable, Codable {
    case instant
    case fast
    case realistic
    case unreliable

    public struct Timing: Sendable, Hashable {
        /// Seconds. A request waits a random time inside this range.
        public let delay: ClosedRange<TimeInterval>
        /// Chance, from 0 to 1, that a request that got through the delay still fails.
        public let failureRate: Double
    }

    /// Loading the inventory.
    public var inventory: Timing {
        switch self {
        case .instant: Timing(delay: 0...0, failureRate: 0)
        case .fast: Timing(delay: 0.05...0.2, failureRate: 0)
        case .realistic: Timing(delay: 0.6...2.0, failureRate: 1.0 / 10)
        case .unreliable: Timing(delay: 0.6...2.0, failureRate: 1.0 / 3)
        }
    }

    /// Placing a bid or Buy now.
    public var bid: Timing {
        switch self {
        case .instant: Timing(delay: 0...0, failureRate: 0)
        case .fast: Timing(delay: 0.05...0.2, failureRate: 0)
        case .realistic: Timing(delay: 0.4...1.5, failureRate: 1.0 / 12)
        case .unreliable: Timing(delay: 0.4...1.5, failureRate: 1.0 / 3)
        }
    }
}
