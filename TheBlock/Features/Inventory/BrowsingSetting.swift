import AuctionKit
import SwiftUI

extension BrowsingView {
    /// The UserDefaults key. Settings and the Mac menu bind to the same key, and `-browsingView compact`
    /// on the command line lands in the same place, since launch arguments fill UserDefaults.
    static let storageKey = "browsingView"
}

extension AuctionPhase {
    var title: String {
        switch self {
        case .live: "Live"
        case .upcoming: "Upcoming"
        case .ended: "Ended"
        }
    }
}
