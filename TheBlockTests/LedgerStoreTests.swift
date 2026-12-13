import AuctionKit
import Foundation
import Testing
@testable import TheBlock

struct LedgerStoreTests {
    private func makeStore() -> LedgerStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("TheBlockTests-\(UUID().uuidString)")
        return LedgerStore(fileURL: folder.appendingPathComponent("TheBlock/ledger.json"))
    }

    @Test func missingFileIsMissing() {
        guard case .missing = makeStore().load(now: .now) else { Issue.record("expected missing"); return }
    }

    @Test func saveCreatesTheFolderAndRoundTrips() throws {
        let store = makeStore()
        let at = Date(timeIntervalSince1970: 1_800_000_000.123456)
        let ledger = BuyerLedger(anchor: at, actions: [.bid(vehicleID: "a", amount: 10_100, at: at), .buyNow(vehicleID: "b", at: at)])
        try store.save(ledger)
        guard case .ledger(let loaded) = store.load(now: .now) else { Issue.record("expected a ledger"); return }
        #expect(loaded == ledger)
    }

    @Test func aSavedLedgerWithBidsKeepsItsRivalSetting() throws {
        let store = makeStore()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let saved = BuyerLedger(anchor: at, actions: [.bid(vehicleID: "a", amount: 10_100, at: at)], rivalEnabled: true)
        try store.save(saved)
        let opening = store.open(now: at, startEmpty: false, rivalEnabled: false)
        #expect(opening.ledger == saved, "bids are never replayed under the other setting")
        #expect(!opening.needsSave)
    }

    @Test func aLedgerFromANewerAppIsMovedAside() throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let newer = #"{"actions":[],"anchor":800000000,"schemaVersion":\#(BuyerLedger.currentSchemaVersion + 1)}"#
        try Data(newer.utf8).write(to: store.fileURL)
        guard case .damaged(let movedTo) = store.load(now: .now) else { Issue.record("expected damaged"); return }
        #expect(movedTo != nil)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test func aSavedLedgerWithoutARivalSettingTakesThePreferredOne() throws {
        let store = makeStore()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save(BuyerLedger(anchor: at, actions: [.bid(vehicleID: "a", amount: 10_100, at: at)], rivalEnabled: nil))
        let opening = store.open(now: at, startEmpty: false, rivalEnabled: false)
        #expect(opening.ledger.rivalEnabled == false)
        #expect(opening.ledger.actions.count == 1)
        #expect(opening.needsSave)
    }

    @Test func anEmptySavedLedgerTakesThePreferredRivalSetting() throws {
        let store = makeStore()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save(BuyerLedger(anchor: at, rivalEnabled: true))
        let opening = store.open(now: at, startEmpty: false, rivalEnabled: false)
        #expect(opening.ledger == BuyerLedger(anchor: at, rivalEnabled: false))
        #expect(opening.needsSave)
        #expect(store.open(now: at, startEmpty: true, rivalEnabled: false).ledger.rivalEnabled == false)
    }

    @Test func damagedFileIsRenamedNotDeleted() throws {
        let store = makeStore()
        try store.save(BuyerLedger(anchor: .now))
        try Data("garbage".utf8).write(to: store.fileURL)
        let now = try Date("2026-12-12T15:30:45Z", strategy: .iso8601)

        guard case .damaged(let moved) = store.load(now: now) else { Issue.record("expected damaged"); return }

        let target = try #require(moved)
        #expect(target.lastPathComponent == "ledger-damaged-20261212T153045Z.json")
        #expect(try String(contentsOf: target, encoding: .utf8) == "garbage")
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))

        // A second damaged file in the same second gets its own name.
        try Data("more garbage".utf8).write(to: store.fileURL)
        guard case .damaged(let second) = store.load(now: now) else { Issue.record("expected damaged"); return }
        #expect(second != nil && second != moved)
    }

    @Test func aFileThatCantBeReadIsUnreadableNotDamaged() throws {
        let store = makeStore()
        try store.save(BuyerLedger(anchor: .now))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.fileURL.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.fileURL.path) }
        guard case .unreadable = store.load(now: .now) else { Issue.record("expected unreadable"); return }
        #expect(FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test func aDamagedFileThatCantBeMovedStaysPut() throws {
        let store = makeStore()
        try store.save(BuyerLedger(anchor: .now))
        try Data("garbage".utf8).write(to: store.fileURL)
        let folder = store.fileURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        guard case .damaged(let moved) = store.load(now: .now) else { Issue.record("expected damaged"); return }
        #expect(moved == nil)
        #expect(try String(contentsOf: store.fileURL, encoding: .utf8) == "garbage")
    }

    @Test func aFixedClockGetsItsOwnFile() {
        #expect(LedgerStore.defaultFileURL(fixedClock: false).lastPathComponent == "ledger.json")
        #expect(LedgerStore.defaultFileURL(fixedClock: true).lastPathComponent == "ledger-fixedNow.json")
    }
}
