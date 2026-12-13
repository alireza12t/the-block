import AuctionKit
import Foundation

/// The choices Settings keeps between launches, in UserDefaults. A launch argument beats these for
/// that launch only. The rival setting here is just the default for a fresh ledger: a ledger with
/// bids carries its own.
struct SavedSettings {
    var defaults: UserDefaults = .standard

    private enum Key {
        static let networkProfile = "networkProfile"
        static let rivalEnabled = "rivalEnabled"
    }

    var networkProfile: NetworkProfile? {
        get { defaults.string(forKey: Key.networkProfile).flatMap(NetworkProfile.init(rawValue:)) }
        nonmutating set { defaults.set(newValue?.rawValue, forKey: Key.networkProfile) }
    }

    var rivalEnabled: Bool? {
        get { defaults.object(forKey: Key.rivalEnabled) as? Bool }
        nonmutating set { defaults.set(newValue, forKey: Key.rivalEnabled) }
    }

    /// Forgets everything saved, so the next launch starts from the defaults.
    func clear() {
        defaults.removeObject(forKey: Key.networkProfile)
        defaults.removeObject(forKey: Key.rivalEnabled)
    }
}
