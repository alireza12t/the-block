import AuctionKit
import Foundation
import os

/// The ledger file: Application Support/TheBlock/ledger.json.
struct LedgerStore: Sendable {
    enum Loaded {
        /// No file yet (first launch).
        case missing
        case ledger(BuyerLedger)
        /// The file was read but isn't a ledger. It was renamed to `movedTo` (nil if even that failed,
        /// in which case it is still in place).
        case damaged(movedTo: URL?)
        /// The file couldn't be read at all (permissions, disk). It is left exactly where it is.
        case unreadable
    }

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// A frozen clock (`-fixedNow`) gets its own file, so screenshots and UI tests never touch the real ledger.
    static func defaultFileURL(fixedClock: Bool = false) -> URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("TheBlock", isDirectory: true).appendingPathComponent(fixedClock ? "ledger-fixedNow.json" : "ledger.json")
    }

    /// Reads the file. A file that was read but isn't a ledger is moved aside, never deleted, so a bug
    /// can't silently destroy someone's bids. A file that can't be read at all is left alone.
    /// `now` only names the moved file.
    func load(now: Date) -> Loaded {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .missing }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return .unreadable
        }
        do {
            return .ledger(try BuyerLedger.jsonDecoder.decode(BuyerLedger.self, from: data))
        } catch is DecodingError {
            return .damaged(movedTo: moveAside(now: now))
        } catch {
            return .unreadable
        }
    }

    /// The ledger to start a launch with, and what to tell the buyer about the file.
    struct Opening {
        let ledger: BuyerLedger
        /// The file doesn't hold `ledger` yet, so it should be written.
        let needsSave: Bool
        /// False when the file on disk must be left alone (it couldn't be read, or couldn't be moved aside).
        let savingEnabled: Bool
        let notice: String?
    }

    /// Reads the file for a launch at `now`. `startEmpty` ignores it and starts a fresh ledger
    /// (`-resetLedger`). `rivalEnabled` is the preferred rival setting: a fresh or empty ledger takes
    /// it, but a ledger with bids keeps its own, so saved bids are never replayed under the other setting.
    func open(now: Date, startEmpty: Bool, rivalEnabled: Bool) -> Opening {
        let fresh = BuyerLedger(anchor: now, rivalEnabled: rivalEnabled)
        let loaded: Loaded = startEmpty ? .missing : load(now: now)
        switch loaded {
        case .ledger(var saved):
            // A file from before the setting existed has no answer yet: take the saved default.
            if saved.rivalEnabled == nil {
                saved.rivalEnabled = rivalEnabled
                return Opening(ledger: saved, needsSave: true, savingEnabled: true, notice: nil)
            }
            guard saved.rivalEnabled != rivalEnabled else {
                return Opening(ledger: saved, needsSave: false, savingEnabled: true, notice: nil)
            }
            guard saved.actions.isEmpty else {
                Self.log.notice("Kept the saved rival setting (\(saved.rivalIsOn)): the saved bids were made with it.")
                return Opening(ledger: saved, needsSave: false, savingEnabled: true, notice: nil)
            }
            saved.rivalEnabled = rivalEnabled
            return Opening(ledger: saved, needsSave: true, savingEnabled: true, notice: nil)
        case .missing:
            return Opening(ledger: fresh, needsSave: true, savingEnabled: true, notice: nil)
        case .damaged(.some):
            return Opening(ledger: fresh, needsSave: true, savingEnabled: true, notice: "Your saved bids couldn't be read, so they were cleared.")
        case .damaged(nil):
            // The damaged file is still in place. Don't write over it.
            return Opening(ledger: fresh, needsSave: false, savingEnabled: false, notice: "Your saved bids couldn't be read. Bids from this session won't be saved.")
        case .unreadable:
            return Opening(ledger: fresh, needsSave: false, savingEnabled: false, notice: "Your saved bids couldn't be opened. Bids from this session won't be saved.")
        }
    }

    private static let log = Logger(subsystem: "com.alireza12t.theblock", category: "LedgerStore")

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
