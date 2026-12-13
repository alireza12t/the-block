import Foundation

/// Everything the app saves: the time anchor and the buyer's actions, in the order they were accepted.
/// Pure data. `AuctionBackend` decides when it is written, and the app's `LedgerStore` reads and writes the file.
public struct BuyerLedger: Codable, Sendable, Hashable {
    /// The layout of the saved file. Bump it when the shape changes in a way old readers can't skip.
    public static let currentSchemaVersion = 1

    public private(set) var schemaVersion: Int
    public var anchor: Date
    public private(set) var actions: [BuyerAction]
    /// Whether simulated dealers answer these bids. Rival replies are replayed, not saved, so the
    /// setting is saved with the bids it applies to. Nil in a file saved before the setting existed:
    /// whoever opens the file fills it in (`LedgerStore.open`), and until then the rival counts as on.
    public var rivalEnabled: Bool?

    /// The setting as the auction uses it.
    public var rivalIsOn: Bool { rivalEnabled ?? true }

    public init(anchor: Date, actions: [BuyerAction] = [], rivalEnabled: Bool? = true) {
        schemaVersion = Self.currentSchemaVersion
        self.anchor = anchor
        self.actions = actions
        self.rivalEnabled = rivalEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, anchor, actions, rivalEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Files from before the version was written are version 1.
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        // A newer app wrote this file. Reading it here could lose what it added, so it is refused.
        guard schemaVersion <= Self.currentSchemaVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion, in: container,
                debugDescription: "Ledger schema version \(schemaVersion) is newer than \(Self.currentSchemaVersion)")
        }
        anchor = try container.decode(Date.self, forKey: .anchor)
        actions = try container.decode([BuyerAction].self, forKey: .actions)
        rivalEnabled = try container.decodeIfPresent(Bool.self, forKey: .rivalEnabled)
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
