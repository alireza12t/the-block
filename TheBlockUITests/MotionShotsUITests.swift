import XCTest

/// Walks through the motion and loading moments for the screenshots and recordings in
/// docs/qa/shots/motion. Runs only when MOTION_SHOTS_DIR is set (TEST_RUNNER_MOTION_SHOTS_DIR on the
/// xcodebuild line), so the normal suite skips it. A screen recording runs beside it from the Mac;
/// each test leaves a mark with the time its moment starts, so the clip can be cut to it.
@MainActor
final class MotionShotsUITests: XCTestCase {
    private var app = XCUIApplication()
    private var folder: URL!
    private var tag = ""

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["MOTION_SHOTS_DIR"] else { throw XCTSkip("Set MOTION_SHOTS_DIR to capture the motion shots") }
        folder = URL(fileURLWithPath: path, isDirectory: true)
        tag = env["MOTION_SHOTS_TAG"].map { "\($0)-" } ?? ""
        continueAfterFailure = true
    }

    // MARK: The moments

    /// Ideas 1 and 2: the bid button shows sending and the win in place, then the rival's bid rolls the price.
    @MainActor
    func testBidAndPriceRoll() throws {
        launch(["-rival", "on", "-sendingHoldMs", "1500"])
        try search("B-0040")
        try openFirstLot()
        mark("bid")
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        pause(1)
        confirm.tap()
        pause(0.7)
        shot("bid-sending")
        pause(1.1)
        shot("bid-confirmed")
        XCTAssertTrue(app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 30))
        mark("rival")
        pause(0.5)
        shot("price-roll-detail")
        pause(3.5)
        shot("price-roll-settled")
    }

    /// Idea 2: a bid that fails shakes the button once and says why in place.
    @MainActor
    func testBidFailure() throws {
        launch([])
        openSettings()
        let toggle = reveal(app.switches["settings.failNext"])
        if toggle.value as? String != "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        app.buttons["Done"].tap()
        pause(0.6)
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        mark("fail")
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["bid.failure"].waitForExistence(timeout: 10))
        pause(0.4)
        shot("bid-failed")
    }

    /// Idea 4: the skeleton on a slow first load.
    @MainActor
    func testSkeleton() throws {
        launch(["-networkProfile", "realistic"], waitForList: false)
        mark("launch")
        pause(0.7)
        shot("skeleton")
        _ = app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 20)
        pause(0.3)
        shot("skeleton-loaded")
    }

    /// Idea 5: paint-chip placeholders, then the zoom into a lot and back.
    @MainActor
    func testPaintChipsAndZoom() throws {
        launch(["-networkProfile", "realistic"], waitForList: true)
        shot("paint-chips")
        pause(3)
        mark("zoom")
        try openFirstLot()
        pause(1)
        shot("zoom-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1.5)
    }

    /// Idea 5's failed state: every photo fails, so the gallery shows the paint chip and its
    /// "Photo unavailable" card.
    func testPhotoUnavailable() throws {
        launch(["-failPhotos"])
        try openFirstLot()
        XCTAssertTrue(app.buttons["photo.retry"].waitForExistence(timeout: 10))
        pause(0.5)
        shot("photo-unavailable")
    }

    /// The outbid banner's View opens the lot with a plain push, not a zoom out of a row that isn't on
    /// screen, and Back returns to the list.
    func testOutbidViewPush() throws {
        // The rival answers on the live clock. On A-0003 it answers a $10,400 bid (as in testReserveMet).
        launch(["-rival", "on"])
        try search("A-0003")
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["bid.chip.100"].tap() }
        // The Fast profile drops a request now and then: the same button then says Try again.
        for _ in 0..<3 {
            confirm.tap()
            if app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10) { break }
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let view = app.buttons["outbid.view"]
        XCTAssertTrue(view.waitForExistence(timeout: 30), "The rival should outbid within about 10 seconds")
        pause(0.5)
        mark("view")
        view.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 5))
        pause(1.2)
        shot("outbid-view-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1.5)
        shot("outbid-view-back")
    }

    /// Ideas 3 and 6, on the real clock. The first three lots end three minutes after a fresh ledger
    /// starts. In their last minute the ring and its ticks show; then, with the list scrolled down,
    /// they end and the pill counts them instead of the rows jumping.
    func testFinalMinuteThenUpdatesPill() throws {
        let started = Date()
        launch([])
        pause(max(0, 128 - Date().timeIntervalSince(started)))
        mark("list")
        shot("countdown-row")
        try openFirstLot()
        mark("detail")
        pause(1)
        shot("countdown-detail")
        pause(8)
        shot("countdown-detail-later")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        let pill = app.buttons["inventory.updates"]
        XCTAssertTrue(pill.waitForExistence(timeout: 90), "The first lots should end and the pill should show")
        mark("pill")
        pause(1.5)
        shot("updates-pill")
        pill.tap()
        pause(0.5)
        shot("updates-applied")
        pause(2)
    }

    /// Idea 7: offline, the folded strip, back online, a failed load with its retry count, and an empty search.
    @MainActor
    func testOfflineRetryAndEmpty() throws {
        launch([])
        setOffline(true)
        mark("offline")
        shot("offline-list")
        app.buttons["offline.hide"].tap()
        pause(0.6)
        shot("offline-folded")
        setOffline(false, settle: 0.5)
        shot("back-online")
        pause(2.5)
        try search("zzzz")
        shot("empty-search")
        // The first load fails, then the store tries again by itself after two seconds.
        launch(["-failFirstLoads", "1"], waitForList: false)
        XCTAssertTrue(app.staticTexts["Couldn't load auctions"].waitForExistence(timeout: 10))
        mark("retry")
        pause(0.3)
        shot("retry-countdown")
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        shot("retry-loaded")
        pause(1.5)
    }

    /// Idea 8: the buyer bids $100 under the reserve on A-0003, which has a rival. The rival's answer
    /// meets the reserve while the buyer watches the detail screen, so the lock opens once.
    func testReserveMet() throws {
        launch(["-rival", "on"])
        try search("A-0003")
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        // The minimum is $10,100 and the reserve $10,500: three steps up is $10,400.
        for _ in 0..<3 { app.buttons["bid.chip.100"].tap() }
        pause(0.3)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: confirm)], timeout: 5)
        // Bring the reserve block up into view.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        pause(0.5)
        shot("reserve-before")
        XCTAssertTrue(app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 20), "The rival should answer")
        mark("reserve")
        pause(0.8)
        shot("reserve-met-detail")
        pause(1.5)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1)
        shot("reserve-met-row")
    }

    // MARK: Helpers

    @MainActor
    private func launch(_ extra: [String], waitForList: Bool = true, keepLedger: Bool = false) {
        if app.state != .notRunning { app.terminate() }
        app = XCUIApplication()
        // The app reads the first value of a flag, so a test's own choice replaces the default here.
        var args = ["-skipOnboarding"]
        if !extra.contains("-networkProfile") { args += ["-networkProfile", "fast"] }
        if !extra.contains("-rival") { args += ["-rival", "off"] }
        if !keepLedger, !extra.contains("-resetLedger") { args.append("-resetLedger") }
        app.launchArguments = args + extra
        if let more = ProcessInfo.processInfo.environment["MOTION_LAUNCH_ARGS"] {
            app.launchArguments += more.split(separator: " ").map(String.init)
        }
        app.launch()
        if waitForList {
            XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 25))
        }
    }

    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    @MainActor
    private func shot(_ name: String) {
        try? app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(tag)\(name).png"))
    }

    /// Appends "name seconds-since-1970" to marks.txt.
    private func mark(_ name: String) {
        let line = "\(tag)\(name) \(Date().timeIntervalSince1970)\n"
        let url = folder.appendingPathComponent("marks.txt")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    @MainActor
    private func openFirstLot() throws {
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10) || app.staticTexts["detail.bar.reason"].waitForExistence(timeout: 2))
    }

    @MainActor
    private func search(_ text: String) throws {
        let field = app.searchFields.firstMatch
        if !field.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
        if app.keyboards.buttons["Search"].exists { app.keyboards.buttons["Search"].tap() }
        pause(0.6)
    }

    @MainActor
    private func openSettings() {
        let button = app.buttons["Settings"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.buttons["settings.browsingView"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func setOffline(_ on: Bool, settle: Double = 0.8) {
        openSettings()
        let toggle = reveal(app.switches["settings.simulateOffline"])
        if (toggle.value as? String == "1") != on { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        app.buttons["Done"].tap()
        pause(settle)
    }

    @MainActor
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<8 where !element.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        }
        return element
    }
}
