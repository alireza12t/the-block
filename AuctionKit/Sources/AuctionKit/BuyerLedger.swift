import Foundation

/// Everything the app saves: the time anchor and the buyer's actions, in the order they were accepted.
/// Pure data. `AuctionBackend` decides when it is written, and the app's `LedgerStore` reads and writes the file.
public struct BuyerLedger: Codable, Sendable, Hashable {
    public var anchor: Date
    public private(set) var actions: [BuyerAction]
    /// Whether simulated dealers answer these bids. Rival replies are replayed, not saved, so the
    /// setting is saved with the bids it applies to.
    public var rivalEnabled: Bool

    public init(anchor: Date, actions: [BuyerAction] = [], rivalEnabled: Bool = true) {
        self.anchor = anchor
        self.actions = actions
        self.rivalEnabled = rivalEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case anchor, actions, rivalEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        anchor = try container.decode(Date.self, forKey: .anchor)
        actions = try container.decode([BuyerAction].self, forKey: .actions)
        // Ledgers saved before the setting moved here were made with the rival on, the default then.
        rivalEnabled = try container.decodeIfPresent(Bool.self, forKey: .rivalEnabled) ?? true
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
