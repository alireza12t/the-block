import XCTest

/// Bursts of screenshots for the SF Symbols animations in docs/qa/shots/symbols: the winning check
/// drawing on, the reserve lock's Magic Replace, the outbid wiggle and the LIVE breath. Runs only
/// when SYMBOL_SHOTS_DIR is set (TEST_RUNNER_SYMBOL_SHOTS_DIR on the xcodebuild line), so the normal
/// suite skips it. Each burst is about ten frames a second, named `<moment>-<frame>.png`.
@MainActor
final class SymbolShotsUITests: XCTestCase {
    private var app = XCUIApplication()
    private var folder: URL!

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["SYMBOL_SHOTS_DIR"] else {
            throw XCTSkip("Set SYMBOL_SHOTS_DIR to capture the symbol shots")
        }
        folder = URL(fileURLWithPath: path, isDirectory: true)
        continueAfterFailure = true
    }

    /// The bid button's check, then the "You're winning" check on the detail screen, draw on.
    func testWinningCheckDrawsOn() throws {
        launchApp(["-rival", "off", "-sendingHoldMs", "900"])
        try search("B-0040")
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        pause(0.6)
        confirm.tap()
        pause(0.6)
        burst("bid-check", count: 16)
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: confirm)], timeout: 8)
        burst("standing-check", count: 12)
    }

    /// The rival meets the reserve on A-0003 while the buyer watches: the lock opens with Magic
    /// Replace, the outbid banner's triangle wiggles and the badge changes.
    func testReserveLockAndOutbidWiggle() throws {
        launchApp(["-rival", "on"])
        try search("A-0003")
        try openFirstLot()
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        // The minimum is $10,100 and the reserve $10,500: three steps up is $10,400.
        for _ in 0..<3 { app.buttons["bid.chip.100"].tap() }
        pause(0.3)
        confirm.tap()
        // The rival answers 4 to 10 seconds after the bid, so shoot from the tap on: the sheet closes,
        // then the lock opens and the banner slides in and wiggles.
        let banner = app.descendants(matching: .any)["outbid.banner"]
        var left = 20
        for frame in 0..<160 where left > 0 {
            shot(String(format: "reserve-outbid-%03d", frame))
            if left < 20 { left -= 1 } else if frame % 6 == 0, banner.exists { left -= 1 }
        }
        XCTAssertTrue(banner.exists, "The rival should answer")
        // Stay on screen while the lock beside the price opens, 1.5 s after the reply.
        pause(4)
    }

    /// The LIVE badges breathe on the list.
    func testLiveBadgeBreathes() throws {
        launchApp([])
        pause(1)
        burst("live", count: 24)
    }

    /// The paint chips breathe while photos load on a slow network, then the photos fade in. Then a
    /// lot's gallery, where the big chip breathes until its photo arrives.
    func testPhotoChipBreathesWhileLoading() throws {
        launchApp(["-networkProfile", "realistic", "-photoDelayMs", "5000"])
        burst("photo-loading", count: 16)
        try openFirstLot()
        burst("photo-loading-detail", count: 12)
    }

    /// With every photo failing, the chip is still and the gallery shows "Photo unavailable".
    func testFailedPhotoStaysStill() throws {
        launchApp(["-failPhotos"])
        pause(2)
        burst("photo-failed", count: 6)
        try openFirstLot()
        pause(2)
        burst("photo-failed-detail", count: 6)
    }

    // MARK: Helpers

    private func launchApp(_ extra: [String]) {
        if app.state != .notRunning { app.terminate() }
        app = XCUIApplication()
        var args = ["-skipOnboarding", "-resetLedger"]
        if !extra.contains("-networkProfile") { args += ["-networkProfile", "fast"] }
        app.launchArguments = args + extra
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 25))
    }

    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    /// Screenshots back to back, as fast as the runner takes them.
    private func burst(_ name: String, count: Int) {
        for frame in 0..<count { shot(String(format: "%@-%02d", name, frame)) }
    }

    private func openFirstLot() throws {
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10))
    }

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
}
