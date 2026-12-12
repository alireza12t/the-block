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
}
