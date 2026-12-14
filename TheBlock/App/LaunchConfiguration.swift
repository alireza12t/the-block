import AuctionKit
import Foundation

/// How the list rows look. The saved choice lives in UserDefaults under `BrowsingView.storageKey`.
enum BrowsingView: String, CaseIterable, Sendable {
    case comfortable
    case compact
}

/// Everything the app reads from launch arguments, parsed in one place. A value left out means
/// "not given", and a value that can't be read counts as not given. These are test and demo hooks,
/// so only Debug builds read them: a Release build always gets the plain defaults.
///
///     -networkProfile instant|fast|realistic|unreliable
///     -rival on|off
///     -resetLedger                 start with an empty ledger
///     -fixedNow 2026-04-03T16:57:00Z   freeze the clock (ISO 8601 with a zone)
///     -skipOnboarding
///     -resetWelcome                forget the saved welcome answer, so the welcome screen shows
///     -resetSettings               forget the saved network profile and other bidders default
///     -sendingHoldMs 3000          how long "Placing bid…" stays up (default 600)
///     -noAutoRetry                 a failed first load waits for the Retry button instead of trying again by itself
///     -failFirstLoads 1            the first N loads fail as if the server didn't answer
///     -failPhotos                  every photo fails to load, so the paint chips and "Photo unavailable" show
///     -photoDelayMs 4000           every photo takes this long to arrive, so the loading chip can be seen
struct LaunchConfiguration: Equatable, Sendable {
    var networkProfile: NetworkProfile?
    var rivalEnabled: Bool?
    var resetLedger = false
    var fixedNow: Date?
    var skipOnboarding = false
    var resetWelcome = false
    var resetSettings = false
    var sendingHoldMs: Int?
    var noAutoRetry = false
    var failFirstLoads = 0
    var failPhotos = false
    var photoDelayMs: Int?

    init() {}

    init(arguments: [String]) {
        #if DEBUG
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
        resetWelcome = arguments.contains("-resetWelcome")
        resetSettings = arguments.contains("-resetSettings")
        sendingHoldMs = value(after: "-sendingHoldMs").flatMap(Int.init)
        noAutoRetry = arguments.contains("-noAutoRetry")
        failFirstLoads = value(after: "-failFirstLoads").flatMap(Int.init) ?? 0
        failPhotos = arguments.contains("-failPhotos")
        photoDelayMs = value(after: "-photoDelayMs").flatMap(Int.init)
        #endif
    }

    /// The minimum time "Placing bid…" stays up. Release builds always use the default, since the launch arguments are not read there.
    var sendingTime: Duration {
        sendingHoldMs.map { .milliseconds($0) } ?? BidFlow.defaultSendingTime
    }

    /// Runs once at launch. A UI test that wants the first-launch screen, or to leave no saved
    /// settings behind, asks for it here, because the saved answers outlive a launch.
    func applyToDefaults(_ defaults: UserDefaults = .standard) {
        if resetWelcome {
            defaults.removeObject(forKey: WelcomeSetting.storageKey)
            defaults.removeObject(forKey: BrowsingView.storageKey)
        }
        if resetSettings {
            SavedSettings(defaults: defaults).clear()
        }
    }

    static let current = LaunchConfiguration(arguments: CommandLine.arguments)

    private static func parseDate(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: .iso8601) { return date }
        return try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}
