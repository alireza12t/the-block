import AuctionKit
import Foundation

/// The ledger file: Application Support/TheBlock/ledger.json.
struct LedgerStore: Sendable {
    enum Loaded {
        /// No file yet (first launch).
        case missing
        case ledger(BuyerLedger)
        /// The file couldn't be read. It was renamed to `damagedFile` (nil if even that failed).
        case damaged(movedTo: URL?)
    }

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    static var defaultFileURL: URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("TheBlock", isDirectory: true).appendingPathComponent("ledger.json")
    }

    /// Reads the file. A file that can't be decoded is moved aside, never deleted, so a bug
    /// can't silently destroy someone's bids. `now` only names the moved file.
    func load(now: Date) -> Loaded {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .missing }
        do {
            let data = try Data(contentsOf: fileURL)
            return .ledger(try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: data))
        } catch {
            return .damaged(movedTo: moveAside(now: now))
        }
    }

    /// Creates the folder if needed and replaces the file in one atomic step.
    func save(_ ledger: BuyerLedger) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let data = try BuyerLedger.jsonEncoder.encode(ledger)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Renames to `ledger-damaged-<timestamp>.json` in the same folder.
    private func moveAside(now: Date) -> URL? {
        let stamp = now.formatted(Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted, timeZone: .gmt))
        let folder = fileURL.deletingLastPathComponent()
        for attempt in 0..<100 {
            let suffix = attempt == 0 ? "" : "-\(attempt)"
            let target = folder.appendingPathComponent("ledger-damaged-\(stamp)\(suffix).json")
            guard !FileManager.default.fileExists(atPath: target.path) else { continue }
            do {
                try FileManager.default.moveItem(at: fileURL, to: target)
                return target
            } catch {
                return nil
            }
        }
        return nil
    }
}
