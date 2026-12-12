import Foundation

public enum AuctionPhase: String, Sendable, Codable, CaseIterable {
    case upcoming
    case live
    case ended
}

/// When one lot's auction opens and closes, as absolute dates.
public struct AuctionWindow: Sendable, Hashable, Codable {
    public let startsAt: Date
    public let endsAt: Date

    public init(startsAt: Date, endsAt: Date) {
        self.startsAt = startsAt
        self.endsAt = endsAt
    }

    /// A live auction is "ending soon" when less than this much time is left.
    public static let endingSoonThreshold: TimeInterval = 5 * 60

    public func phase(at now: Date) -> AuctionPhase {
        if now < startsAt { return .upcoming }
        if now < endsAt { return .live }
        return .ended
    }

    public func isEndingSoon(at now: Date) -> Bool {
        phase(at: now) == .live && endsAt.timeIntervalSince(now) < Self.endingSoonThreshold
    }
}
