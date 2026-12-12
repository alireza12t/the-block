import AuctionKit
import Foundation

/// How the list rows look. Task 10 owns the UI side of this; it's parsed here with the other launch arguments.
enum BrowsingView: String, CaseIterable, Sendable {
    case comfortable
    case compact
}

/// Everything the app reads from launch arguments, parsed in one place. A value left out means
/// "not given", and a value that can't be read counts as not given.
///
///     -networkProfile instant|fast|realistic|unreliable
///     -rival on|off
///     -resetLedger                 start with an empty ledger
///     -fixedNow 2026-04-03T16:57:00Z   freeze the clock (ISO 8601 with a zone)
///     -skipOnboarding
///     -browsingView compact|comfortable
struct LaunchConfiguration: Equatable, Sendable {
    var networkProfile: NetworkProfile?
    var rivalEnabled: Bool?
    var resetLedger = false
    var fixedNow: Date?
    var skipOnboarding = false
    var browsingView: BrowsingView?

    init() {}

    init(arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }

        networkProfile = value(after: "-networkProfile").flatMap(NetworkProfile.init(rawValue:))
        rivalEnabled = switch value(after: "-rival") {
        case "on": true
        case "off": false
        default: nil
        }
        resetLedger = arguments.contains("-resetLedger")
        fixedNow = value(after: "-fixedNow").flatMap(Self.parseDate)
        skipOnboarding = arguments.contains("-skipOnboarding")
        browsingView = value(after: "-browsingView").flatMap(BrowsingView.init(rawValue:))
    }

    static let current = LaunchConfiguration(arguments: CommandLine.arguments)

    private static func parseDate(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: .iso8601) { return date }
        return try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}
