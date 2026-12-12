import Foundation

/// Something the buyer did. Only accepted actions are saved; prices and outcomes are recomputed from these.
/// `at` must be the same `now` the action was validated against (when the request arrives), not the tap time,
/// or the replay can judge it against a different state and drop it.
public enum BuyerAction: Codable, Sendable, Hashable {
    case bid(vehicleID: String, amount: Int, at: Date)
    case buyNow(vehicleID: String, at: Date)

    public var vehicleID: String {
        switch self {
        case .bid(let vehicleID, _, _), .buyNow(let vehicleID, _): vehicleID
        }
    }

    public var date: Date {
        switch self {
        case .bid(_, _, let at), .buyNow(_, let at): at
        }
    }
}
