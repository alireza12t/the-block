import Foundation

/// Everything the app saves: the time anchor and the buyer's actions, in the order they were accepted.
/// Pure data. `AuctionBackend` decides when it is written, and the app's `LedgerStore` reads and writes the file.
public struct BuyerLedger: Codable, Sendable, Hashable {
    public var anchor: Date
    public private(set) var actions: [BuyerAction]

    public init(anchor: Date, actions: [BuyerAction] = []) {
        self.anchor = anchor
        self.actions = actions
    }

    public mutating func append(_ action: BuyerAction) {
        actions.append(action)
    }

    public func actions(for vehicleID: String) -> [BuyerAction] {
        actions.filter { $0.vehicleID == vehicleID }
    }

    // Save and load with these. Dates stay as full-precision seconds (deferredToDate): the replay
    // compares action times with rival reply times to the instant, and rounding could reorder them.
    public static var jsonEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .deferredToDate
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    public static var jsonDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return decoder
    }
}
