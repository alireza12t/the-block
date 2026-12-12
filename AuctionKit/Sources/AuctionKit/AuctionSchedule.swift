import Foundation

/// A vehicle left out of the schedule, and why.
public struct MalformedAuctionStart: Error, Sendable, Hashable {
    public enum Reason: Sendable, Hashable {
        /// `auction_start` couldn't be read as a date.
        case unreadableDate
        /// Another vehicle earlier in the list already has this id. The first one wins.
        case duplicateID
    }

    public let vehicleID: String
    /// The raw `auction_start` of the vehicle that was left out.
    public let value: String
    public let reason: Reason
}

/// Turns the data's past, zoneless start times into live auction windows.
///
/// Every start moves by one offset, `anchor - referenceInstant`, where the anchor is the
/// moment of first launch. So at the anchor the lots look exactly as they did at
/// 2026-04-03 12:57 Toronto. Nothing here reads the system clock: the anchor and `now`
/// are always passed in.
public struct AuctionSchedule: Sendable {
    public static let timeZone = TimeZone(identifier: "America/Toronto")!

    /// Every auction runs 24 hours.
    public static let auctionLength: TimeInterval = 24 * 60 * 60

    /// The data moment that the anchor maps to: 2026-04-03 12:57 Toronto (16:57 UTC).
    public static let referenceInstant: Date = parseStart("2026-04-03T12:57:00")!

    /// Parsed start of each vehicle, in data time, by vehicle id.
    public let starts: [String: Date]

    /// Vehicles left out: an unreadable start, or an id that was already used.
    public let malformed: [MalformedAuctionStart]

    public init(vehicles: [Vehicle]) {
        var starts: [String: Date] = [:]
        var malformed: [MalformedAuctionStart] = []
        for vehicle in vehicles {
            let reason: MalformedAuctionStart.Reason
            if starts[vehicle.id] != nil {
                reason = .duplicateID
            } else if let start = Self.parseStart(vehicle.auctionStart) {
                starts[vehicle.id] = start
                continue
            } else {
                reason = .unreadableDate
            }
            malformed.append(MalformedAuctionStart(vehicleID: vehicle.id, value: vehicle.auctionStart, reason: reason))
        }
        self.starts = starts
        self.malformed = malformed
    }

    /// The shifted window for one vehicle, or nil if it has no valid start.
    public func window(for vehicleID: String, anchor: Date) -> AuctionWindow? {
        starts[vehicleID].map { Self.window(parsedStart: $0, anchor: anchor) }
    }

    /// Shifted windows for every vehicle with a valid start, by vehicle id.
    public func windows(anchor: Date) -> [String: AuctionWindow] {
        starts.mapValues { Self.window(parsedStart: $0, anchor: anchor) }
    }

    /// The anchor to switch to at launch, or nil to keep the stored one.
    public func newAnchor(replacing storedAnchor: Date, now: Date) -> Date? {
        Self.newAnchor(windows: Array(windows(anchor: storedAnchor).values), now: now)
    }

    // MARK: - Pure building blocks

    /// Parses a zoneless "yyyy-MM-ddTHH:mm:ss" string as America/Toronto wall time.
    /// `ISO8601DateFormatter` rejects strings with no zone, so we use a fixed-format,
    /// non-lenient parse strategy, then format the result back and require an exact
    /// match. That round trip rejects rolled-over values like month 13 or February 30.
    public static func parseStart(_ text: String) -> Date? {
        guard let date = try? startFormat.parseStrategy.parse(text) else { return nil }
        return startFormat.format(date) == text ? date : nil
    }

    public static func window(parsedStart: Date, anchor: Date) -> AuctionWindow {
        let startsAt = parsedStart.addingTimeInterval(anchor.timeIntervalSince(referenceInstant))
        return AuctionWindow(startsAt: startsAt, endsAt: startsAt.addingTimeInterval(auctionLength))
    }

    /// Re-anchor (return `now`) only when no lot is live at `now`. Bids are only allowed on
    /// live lots, so this never drops a bid on a lot that could still be bid on. Returns nil
    /// for an empty schedule, so bad data doesn't re-anchor on every launch.
    public static func newAnchor(windows: [AuctionWindow], now: Date) -> Date? {
        guard !windows.isEmpty else { return nil }
        let anyLive = windows.contains { $0.phase(at: now) == .live }
        return anyLive ? nil : now
    }

    private static let startFormat = Date.VerbatimFormatStyle(
        format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)T\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: timeZone,
        calendar: Calendar(identifier: .gregorian)
    )
}
