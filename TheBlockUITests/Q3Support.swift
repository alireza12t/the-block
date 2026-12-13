import XCTest

/// Helpers for the Q3 network and edge case runs. Exploration tests (`Q3ExploreUITests`) only run when the
/// environment variable `Q3_EXPLORE` is set; they write screenshots and notes to `Q3_SHOTS_DIR`.
/// The scripts that set up the simulator are described in docs/qa/QA-REPORT.md (section Q3).
enum Q3 {
    /// Where the Settings form is on screen, measured when it opened (its first row scrolls out of the tree).
    @MainActor static var formFrame = CGRect.zero

    static let fixedNow = "2026-12-12T15:00:00Z"
    static let bundleID = "com.alireza12t.theblock"

    static var env: [String: String] { ProcessInfo.processInfo.environment }
    static var shotsDir: URL? { env["Q3_SHOTS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) } }
    static var tag: String { env["Q3_TAG"] ?? "dev" }
    static var explores: Bool { env["Q3_EXPLORE"] != nil }

    /// Arguments for a calm, repeatable launch. Add or replace flags per test.
    static func args(profile: String = "fast", rival: String = "off", fixedNow: String? = Q3.fixedNow, resetLedger: Bool = true, extra: [String] = []) -> [String] {
        var out = ["-skipOnboarding", "-networkProfile", profile, "-rival", rival, "-browsingView", "compact", "-hasSeenWelcome", "YES"]
        if let fixedNow { out += ["-fixedNow", fixedNow] }
        if resetLedger { out.append("-resetLedger") }
        return out + extra
    }

    static func note(_ text: String) {
        print("Q3 NOTE: \(text)")
        guard let dir = shotsDir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(tag)-notes.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    @MainActor
    static func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        guard let dir = shotsDir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? png.write(to: dir.appendingPathComponent("\(tag)-\(name).png"))
    }
}

extension XCUIApplication {
    var inventoryList: XCUIElement { descendants(matching: .any)["inventory.list"] }

    /// A lot row by position among the visible rows (any lot, not only the first).
    func lotRow(at index: Int) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS ', Lot '")
        if XCUIApplication.runsOnIPad { return cells.containing(predicate).element(boundBy: index) }
        return buttons.matching(predicate).element(boundBy: index)
    }

    /// A lot row whose label has this lot number.
    func lotRow(lot: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS %@", ", Lot \(lot)")
        if XCUIApplication.runsOnIPad { return cells.containing(predicate).element(boundBy: 0) }
        return buttons.matching(predicate).element(boundBy: 0)
    }

    /// The offline banner by its id: its words now start with the time the connection dropped.
    var offlineBanner: XCUIElement {
        descendants(matching: .any)["offline.banner"].firstMatch
    }
}

extension XCTestCase {
    /// Waits for a condition without failing the test, and says whether it held.
    @MainActor
    func eventually(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }
}

/// Reaching into the simulator's copy of the app's folder, to prepare or read the ledger file.
/// Only works on a simulator, where the test runner can see the Mac's files. Used by the exploration tests.
enum Q3Container {
    /// Application Support/TheBlock of the installed app, or nil when it can't be found.
    static func supportFolder() -> URL? {
        guard let udid = Q3.env["Q3_UDID"], let home = Q3.env["Q3_HOME"] else { return nil }
        let root = URL(fileURLWithPath: home).appendingPathComponent("Library/Developer/CoreSimulator/Devices/\(udid)/data/Containers/Data/Application")
        guard let ids = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        for id in ids {
            let meta = root.appendingPathComponent(id).appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let data = try? Data(contentsOf: meta),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  plist["MCMMetadataIdentifier"] as? String == Q3.bundleID else { continue }
            return root.appendingPathComponent(id).appendingPathComponent("Library/Application Support/TheBlock", isDirectory: true)
        }
        return nil
    }

    static func write(_ name: String, _ data: Data) -> Bool {
        guard let folder = supportFolder() else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (try? data.write(to: folder.appendingPathComponent(name))) != nil
    }

    static func read(_ name: String) -> String? {
        guard let folder = supportFolder(), let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func list() -> [String] {
        guard let folder = supportFolder() else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    static func remove(_ name: String) {
        guard let folder = supportFolder() else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }

    /// Removes the ledger files and any moved-aside copies, so a run starts from nothing.
    static func clean() {
        for name in list() where name.hasPrefix("ledger") { remove(name) }
    }

    /// Seconds since 2001-01-01, the way the ledger file stores dates.
    static func seconds(_ date: Date) -> Double { date.timeIntervalSinceReferenceDate }
}

/// Steps shared by the exploration scripts and the committed Q3 tests.
extension XCTestCase {

    @MainActor
    func openSettings(_ app: XCUIApplication) {
        if !app.buttons["Settings"].firstMatch.exists { for name in ["Close", "Cancel"] where app.buttons[name].exists { app.buttons[name].tap(); break } }
        if !app.buttons["Settings"].firstMatch.waitForExistence(timeout: 3) {
            Q3.shot("debug-no-settings-button")
            Q3.note("no Settings button; buttons: \(app.buttons.allElementsBoundByIndex.map { $0.label })")
        }
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.browsingView"].firstMatch.waitForExistence(timeout: 5))
        Q3.formFrame = app.collectionViews.containing(.button, identifier: "settings.browsingView").element.frame
    }

    /// Drags up inside the form, which works on a phone sheet and on the smaller iPad sheet.
    @MainActor
    func dragForm(_ app: XCUIApplication) {
        let screen = app.frame
        func point(_ y: Double) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: CGVector(dx: Q3.formFrame.midX / screen.width, dy: (Q3.formFrame.minY + Q3.formFrame.height * y) / screen.height))
        }
        point(0.8).press(forDuration: 0.05, thenDragTo: point(0.2))
    }

    /// Scrolls the Settings form until the switch is clear, then flips it only if it is not already in the wanted state.
    @MainActor
    func setSwitch(_ id: String, on: Bool, in app: XCUIApplication, verify: Bool = true) {
        let toggle = app.switches[id]
        var swipes = 0
        while (!toggle.exists || toggle.frame.midY > Q3.formFrame.minY + Q3.formFrame.height * 0.6) && swipes < 6 {
            dragForm(app)
            swipes += 1
        }
        XCTAssertTrue(toggle.exists, "switch \(id) not found")
        if (toggle.value as? String == "1") != on {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        if verify { XCTAssertEqual(toggle.value as? String, on ? "1" : "0") }
    }

    @MainActor
    func resetDemo(_ app: XCUIApplication) {
        let reset = app.buttons["settings.reset"]
        var swipes = 0
        while (!reset.exists || reset.frame.midY > Q3.formFrame.minY + Q3.formFrame.height * 0.7) && swipes < 6 {
            dragForm(app)
            swipes += 1
        }
        reset.tap()
        app.buttons["Reset demo auctions"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }

    @MainActor
    func closeSettings(_ app: XCUIApplication) {
        app.buttons["Done"].tap()
        _ = app.buttons["settings.browsingView"].firstMatch.waitForNonExistence(timeout: 3)
    }

    @MainActor
    func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))
        return app
    }

    @MainActor
    func openLot(_ lot: String, in app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        if !field.exists { app.inventoryList.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(lot)
        let row = app.lotRow(at: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
    }
}
