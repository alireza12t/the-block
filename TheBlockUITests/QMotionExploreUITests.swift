#if os(iOS)
import XCTest

/// QA exploration scripts for the motion and loading work (PR 18). They look, time and take screenshots;
/// they only fail when a step can't run. Skipped unless `QMOTION_EXPLORE` is set, so they never run in CI.
///
/// Environment (pass with the `TEST_RUNNER_` prefix on the xcodebuild line):
/// - `QMOTION_EXPLORE`: any value, turns the tests on.
/// - `QMOTION_DIR`: folder for screenshots and `notes.log`.
/// - `QMOTION_TAG`: file name prefix, for example `i17-rm`.
/// - `QMOTION_ARGS`: extra launch arguments, split on spaces.
/// Findings are written up in docs/qa/QA-REPORT.md (section QMotion).
@MainActor
final class QMotionExploreUITests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var app = XCUIApplication()
    private var dir: URL? { env["QMOTION_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) } }
    private var tag: String { env["QMOTION_TAG"] ?? "dev" }
    private var isPad: Bool { XCUIApplication.runsOnIPad }

    override func setUp() async throws {
        try XCTSkipUnless(env["QMOTION_EXPLORE"] != nil, "Set QMOTION_EXPLORE to run the QMotion exploration scripts")
        continueAfterFailure = true
        do {
            let ui = UIApplication.shared
            note("settings \(name): size \(ui.preferredContentSizeCategory.rawValue), reduceMotion \(UIAccessibility.isReduceMotionEnabled), "
                + "increaseContrast \(UIAccessibility.isDarkerSystemColorsEnabled), reduceTransparency \(UIAccessibility.isReduceTransparencyEnabled), "
                + "dark \(UITraitCollection.current.userInterfaceStyle == .dark), voiceOver \(UIAccessibility.isVoiceOverRunning)")
        }
    }

    // MARK: Sweep: the quick pass of every idea, run once per condition

    /// Skeleton, list, countdown ring, a bid, price roll after the rival's answer, offline, a failed load
    /// retrying by itself, failed photos, an empty search. About two minutes.
    func testSweep() throws {
        // Idea 4: the skeleton, 0.1 s (blank), then rows.
        begin(["-networkProfile", "realistic"], waitForList: false)
        pause(0.1); shot("01-skeleton-100ms")
        pause(0.6); shot("02-skeleton-700ms")
        wait(app.inventoryList, 20)
        pause(1.5); shot("03-list")
        // Idea 3: ring on the row (the ledger starts every Live lot at 3 minutes).
        note("row 0 label: \(app.firstLotRow.label)")
        // Idea 1 and 2 and 8: bid on B-0040, rival answers.
        begin(["-rival", "on", "-sendingHoldMs", "1500"])
        try search("B-0040")
        shot("04-search-b0040")
        try openFirstLot()
        shot("05-detail-top")
        note("countdown: \(describe(app.descendants(matching: .any)["detail.countdown"]))")
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        shot("06-bid-sheet")
        confirm.tap()
        pause(0.6); shot("07-bid-sending"); note("confirm while sending: '\(confirm.label)' enabled \(confirm.isEnabled)")
        pause(0.9); shot("08-bid-winning"); note("confirm while winning: '\(confirm.exists ? confirm.label : "gone")'")
        if app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 30) {
            pause(0.4); shot("09-outbid-roll-early")
            note("price tag: \(describe(app.descendants(matching: .any)["price.tag"].firstMatch))")
            pause(1.0); shot("10-outbid-roll-settled")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            pause(0.8); shot("11-list-after-outbid")
        } else { note("NO outbid banner within 30 s") }
        // Idea 7: offline.
        begin([])
        setOffline(true); shot("12-offline-list")
        note("offline banner: \(describe(app.offlineBanner))")
        if app.buttons["offline.hide"].exists { app.buttons["offline.hide"].tap(); pause(0.6); shot("13-offline-folded") }
        try openFirstLot(); pause(0.5); shot("14-offline-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        setOffline(false, settle: 0.4); shot("15-back-online"); pause(2.5)
        try search("zzzz"); shot("16-empty-search")
        // Idea 7: first load fails twice, tries again by itself.
        begin(["-failFirstLoads", "2"], waitForList: false)
        var seen = Set<String>()
        let t0 = Date()
        while Date().timeIntervalSince(t0) < 14, !app.inventoryList.exists {
            let c = app.descendants(matching: .any)["inventory.retryCountdown"]
            let text = c.exists ? c.label : (app.staticTexts["Couldn't load auctions"].exists ? "failed, no countdown" : "no failed screen yet")
            if seen.insert(text).inserted {
                note("+\(String(format: "%.1f", Date().timeIntervalSince(t0))) s after launch returned: \(text)")
                if seen.count <= 3 { shot("17-load-failed-\(seen.count)") }
            }
            pause(0.4)
        }
        note("recovered by itself after \(String(format: "%.1f", Date().timeIntervalSince(t0))) s: \(app.inventoryList.exists)")
        wait(app.inventoryList, 5); shot("18-recovered")
        // Idea 5: photos fail.
        begin(["-failPhotos"])
        pause(1); shot("19-failphotos-list")
        try openFirstLot()
        _ = app.buttons["photo.retry"].waitForExistence(timeout: 10)
        pause(0.4); shot("20-failphotos-detail")
        try reserveScenario()
    }

    /// Idea 8: a $10,400 bid on A-0003 (reserve $10,500). The rival's answer meets the reserve.
    func reserveScenario() throws {
        begin(["-rival", "on"])
        try search("A-0003")
        try openFirstLot()
        note("reserve before: \(describe(app.descendants(matching: .any)["detail.reserve"]))")
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["bid.chip.100"].tap() }
        for _ in 0..<3 {
            confirm.tap()
            if app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10) { break }
        }
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: confirm)], timeout: 5)
        drag(0.7, 0.4); pause(0.4); shot("21-reserve-before")
        note("reserve after my bid: \(describe(app.descendants(matching: .any)["detail.reserve"]))")
        if app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 25) {
            mark("reserve")
            pause(0.2); shot("22-reserve-met-0.2s")
            pause(0.8); shot("23-reserve-met-1s")
            note("reserve after rival: \(describe(app.descendants(matching: .any)["detail.reserve"]))")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            pause(0.8); shot("24-reserve-row")
        } else { note("NO rival answer within 25 s") }
    }

    func testReserve() throws { try reserveScenario() }

    // MARK: Per idea

    /// Idea 3 and 6, on the real clock: ring in the last minute, then the pill when lots end while scrolled down.
    func testLongClockCountdownAndPill() throws {
        let started = Date()
        begin([])
        pause(max(0, 100 - Date().timeIntervalSince(started)))
        shot("30-row-ring-80s-left")
        try openFirstLot()
        for (i, s) in [0.5, 12, 25].enumerated() {
            pause(s); shot("31-detail-ring-\(i)")
            note("detail.countdown at \(Int(Date().timeIntervalSince(started))) s: \(describe(app.descendants(matching: .any)["detail.countdown"]))")
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(0.8)
        drag(0.75, 0.45)
        shot("32-scrolled")
        let pill = app.buttons["inventory.updates"]
        if pill.waitForExistence(timeout: 120) {
            pause(0.8); shot("33-pill")
            note("pill: \(describe(pill))")
            let beforeFrames = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).allElementsBoundByIndex.prefix(3).map { $0.label }
            note("rows while held: \(beforeFrames)")
            // Back to top by scrolling up.
            drag(0.4, 0.9); drag(0.4, 0.9); drag(0.4, 0.9); drag(0.4, 0.9)
            pause(0.5); shot("34-after-scroll-back-to-top")
            note("pill still there after scrolling to top: \(pill.exists)")
        } else { note("NO pill within 120 s") }
    }

    /// Risk 1: with filters on, pull down to reveal search, on this device and OS.
    func testSearchPullDownWithFilters() throws {
        begin([])
        let filters = app.buttons["Filters"].firstMatch
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        filters.tap()
        let sedan = app.buttons.matching(NSPredicate(format: "label == 'Sedan'")).firstMatch
        if sedan.exists { sedan.tap() }
        let clean = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Clean title only'")).firstMatch
        if clean.waitForExistence(timeout: 3) { clean.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        shot("40-filters-sheet")
        app.buttons["Show results"].tap()
        pause(1.2); shot("41-filtered-list")
        let field = searchField
        note("search field visible before pull: \(field.exists)")
        for (i, (a, b)) in [(0.3, 0.7), (0.25, 0.8), (0.35, 0.6)].enumerated() where !field.exists {
            drag(a, b); pause(0.8)
            note("pull \(i) from \(a) to \(b): search field visible \(field.exists)")
        }
        shot("42-after-pull")
        if field.exists { field.tap(); field.typeText("civic"); pause(0.8); shot("43-searching") }
    }

    /// Risk 2: a failed first load, then three manual Retry taps right away, then wait. What does the screen say after each?
    func testManualRetryCountsTowardAutoRetries() throws {
        begin(["-failFirstLoads", "9"], waitForList: false)
        let start = Date()
        func state() -> String {
            let c = app.descendants(matching: .any)["inventory.retryCountdown"]
            if c.exists { return c.label }
            if app.staticTexts["It stopped trying by itself."].exists { return "stopped note" }
            if app.inventoryList.exists { return "list" }
            return app.staticTexts["Couldn't load auctions"].exists ? "failed, no countdown" : "loading"
        }
        for tap in 0...3 {
            _ = app.staticTexts["Couldn't load auctions"].waitForExistence(timeout: 12)
            pause(0.6)
            note("before tap \(tap) at +\(Int(Date().timeIntervalSince(start))) s: \(state())")
            shot("50-before-tap-\(tap)")
            if tap < 3 { app.buttons["inventory.retry"].tap() }
        }
        var last = ""
        while Date().timeIntervalSince(start) < 75 {
            let now = state()
            if now != last { note("+\(Int(Date().timeIntervalSince(start))) s: \(now)"); last = now; shot("51-wait-\(Int(Date().timeIntervalSince(start)))") }
            pause(0.5)
        }
        note("end state: \(state())")
    }

    /// Idea 7: a first load that fails five times. Auto retry waits 2, 4, 8, 16 s and stops; Retry now still works.
    func testAutoRetryStopsAfterFour() throws {
        begin(["-failFirstLoads", "5"], waitForList: false)
        let start = Date()
        var lastText = ""
        var shots = 0
        while Date().timeIntervalSince(start) < 45 {
            let c = app.descendants(matching: .any)["inventory.retryCountdown"]
            let text = c.exists ? c.label : (app.staticTexts["It stopped trying by itself."].exists ? "stopped note" : (app.inventoryList.exists ? "list" : "failed, no countdown"))
            if text != lastText {
                note("+\(String(format: "%.1f", Date().timeIntervalSince(start))) s: \(text)")
                lastText = text
                if shots < 6 { shot("52-auto-\(shots)"); shots += 1 }
            }
            pause(0.5)
        }
        shot("53-after-45s")
        if app.buttons["inventory.retry"].exists { app.buttons["inventory.retry"].tap() }
        note("manual retry after the stop worked: \(app.inventoryList.waitForExistence(timeout: 10))")
        shot("54-after-manual")
    }

    /// Risk 3: a lot pushed from the outbid banner, then the same lot from My bids, then Back in Inventory.
    func testBannerPushedLotThenMyBidsThenBack() throws {
        begin(["-rival", "on"])
        try search("A-0003")
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["bid.chip.100"].tap() }
        for _ in 0..<3 {
            confirm.tap()
            if app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10) { break }
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let view = app.buttons["outbid.view"]
        XCTAssertTrue(view.waitForExistence(timeout: 30))
        view.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 5))
        pause(1); shot("60-banner-pushed-detail")
        // Now My bids, the same lot.
        app.tabBars.buttons["My bids"].tap()
        pause(0.8); shot("61-mybids")
        app.firstLotRow.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 8))
        pause(1); shot("62-mybids-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(0.2); shot("63-mybids-back-0.2s")
        pause(1.2); shot("64-mybids-back")
        app.tabBars.buttons["Inventory"].tap()
        pause(1); shot("65-inventory-after")
        note("Inventory shows a detail still pushed: \(app.buttons["detail.bid"].exists)")
        if app.buttons["detail.bid"].exists {
            app.navigationBars.buttons.element(boundBy: 0).tap()
            pause(0.3); shot("66-inventory-back-0.3s")
            pause(1.2); shot("67-inventory-back")
        }
    }

    /// Idea 5 on its own: chips with a slow network, zoom in and out, and the video-friendly frames.
    func testChipsAndZoom() throws {
        begin(["-networkProfile", "realistic"], waitForList: false)
        pause(0.5); shot("70-chips-early")
        wait(app.inventoryList, 20)
        pause(0.3); shot("71-chips-arriving")
        pause(3); shot("72-photos-in")
        try openFirstLot(); pause(1); shot("73-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1.2); shot("74-back")
    }

    // MARK: Helpers

    private func begin(_ extra: [String], waitForList: Bool = true) {
        if app.state != .notRunning { app.terminate() }
        app = XCUIApplication()
        var args = ["-skipOnboarding"]
        if !extra.contains("-networkProfile") { args += ["-networkProfile", "fast"] }
        if !extra.contains("-rival") { args += ["-rival", "off"] }
        if !extra.contains("-resetLedger") { args.append("-resetLedger") }
        app.launchArguments = args + extra
        if let more = env["QMOTION_ARGS"] { app.launchArguments += more.split(separator: " ").map(String.init) }
        mark("launch")
        app.launch()
        if waitForList { wait(app.inventoryList, 25) }
    }

    /// Appends "tag-name epoch-seconds" to marks.txt, so a screen recording running beside the test can be cut to the moment.
    private func mark(_ label: String) {
        guard let dir else { return }
        let line = "\(tag)-\(label) \(Date().timeIntervalSince1970)\n"
        let url = dir.appendingPathComponent("marks.txt")
        if let handle = try? FileHandle(forWritingTo: url) { handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close() }
        else { try? Data(line.utf8).write(to: url) }
    }

    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func wait(_ element: XCUIElement, _ timeout: TimeInterval) {
        if !element.waitForExistence(timeout: timeout) { note("timed out waiting for \(element)") }
    }

    private func describe(_ e: XCUIElement) -> String {
        guard e.exists else { return "missing" }
        return "label '\(e.label)' value '\(String(describing: e.value))' frame \(e.frame)"
    }

    private func note(_ text: String) {
        print("QMOTION NOTE: \(text)")
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(tag)-notes.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) [\(name.split(separator: " ").last.map { String($0.dropLast()) } ?? "")] \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(tag)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent("\(tag)-\(name).png"))
    }

    private func drag(_ from: Double, _ to: Double) {
        app.coordinate(withNormalizedOffset: CGVector(dx: isPad ? 0.2 : 0.5, dy: from))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: isPad ? 0.2 : 0.5, dy: to)))
    }

    private var searchField: XCUIElement {
        let s = app.searchFields.firstMatch
        return s.exists ? s : app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS 'Make, model'")).firstMatch
    }

    private func openFirstLot() throws {
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10) || app.staticTexts["detail.bar.reason"].waitForExistence(timeout: 2))
    }

    private func search(_ text: String) throws {
        let field = searchField
        if !field.exists { drag(0.3, 0.7) }
        if !field.waitForExistence(timeout: 5) { shot("debug-no-search"); note(app.debugDescription.split(separator: "\n").filter { $0.contains("earch") || $0.contains("TextField") }.joined(separator: " | ")) }
        field.tap()
        let clear = app.buttons["Clear text"].firstMatch
        if clear.exists { clear.tap() }
        field.typeText(text)
        if app.keyboards.buttons["Search"].exists { app.keyboards.buttons["Search"].tap() }
        pause(0.6)
    }

    private func openSettings() {
        let button = app.buttons["Settings"].firstMatch
        if !button.exists, app.buttons["Cancel"].exists { app.buttons["Cancel"].tap(); pause(0.5) }
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.buttons["settings.browsingView"].firstMatch.waitForExistence(timeout: 5))
    }

    private func setOffline(_ on: Bool, settle: Double = 0.8) {
        openSettings()
        let toggle = reveal(app.switches["settings.simulateOffline"])
        if (toggle.value as? String == "1") != on { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        app.buttons["Done"].tap()
        pause(settle)
    }

    private func reveal(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<8 where !element.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        }
        return element
    }
}

#endif
