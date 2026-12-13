import XCTest

final class SettingsUITests: XCTestCase {
    private static let fixedNow = "2026-12-12T15:00:00Z"

    /// Flipping "Other bidders" asks first. Cancel leaves it alone; Restart switches it, and the
    /// choice is saved with the ledger, so the next launch still has it.
    @MainActor
    func testOtherBiddersAsksBeforeRestarting() throws {
        try XCTSkipIf(XCUIApplication.runsOnIPad, "The confirmation is a popover on iPad, with no message text to read")
        addTeardownBlock { @MainActor in
            // Leave no saved default behind for other tests.
            let cleanup = XCUIApplication()
            cleanup.launchArguments = ["-resetSettings", "-resetLedger", "-networkProfile", "instant", "-skipOnboarding", "-fixedNow", Self.fixedNow]
            cleanup.launch()
            _ = cleanup.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10)
            cleanup.terminate()
        }
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "on", "-resetLedger", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        let rival = openSettingsAndFindRival(in: app)
        XCTAssertEqual(rival.value as? String, "1")

        flip(rival)
        XCTAssertTrue(app.staticTexts["Turning other bidders on or off restarts the demo auctions and clears your bids."].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertEqual(rival.value as? String, "1", "Cancel leaves the setting as it was")

        flip(rival)
        let restart = app.buttons["Restart"]
        XCTAssertTrue(restart.waitForExistence(timeout: 5))
        restart.tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: rival)
        XCTAssertEqual(XCTWaiter().wait(for: [off], timeout: 5), .completed)

        // No `-rival` and no `-resetLedger`: the next launch reads what was saved. The app's default
        // is on, so off here can only come from what the restart saved.
        app.terminate()
        app.launchArguments = ["-networkProfile", "instant", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        XCTAssertEqual(openSettingsAndFindRival(in: app).value as? String, "0")
    }

    /// Debug only: "Fail the next request" makes the next bid fail, and Try again then works.
    @MainActor
    func testFailTheNextRequestFailsOneBidThenTryAgainWorks() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "fast", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        app.buttons["Settings"].firstMatch.tap()
        let failNext = app.switches["settings.failNext"]
        if !failNext.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(failNext.waitForExistence(timeout: 5))
        flip(failNext)
        XCTAssertEqual(failNext.value as? String, "1")
        app.buttons["Done"].tap()

        app.firstLotRow.tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        let failure = app.descendants(matching: .any)["bid.failure"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "The armed request should fail")
        XCTAssertTrue(failure.label.contains("Couldn't reach the auction"), "Failure reads \(failure.label)")

        // The switch cleared itself, so Try again goes through.
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
    }

    /// Debug only: "Simulate offline" shows the offline banner and pauses bidding, and turning it off restores both.
    @MainActor
    func testSimulateOfflinePausesBiddingAndComesBack() throws {
        // Written for the phone's push navigation. On the iPad Pro (iOS 26) the second visit to Settings
        // doesn't find its switch, so it stays an iPhone test until the iPad flow is walked by hand.
        try XCTSkipIf(XCUIApplication.runsOnIPad, "iPhone flow")
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "fast", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        app.buttons["Settings"].firstMatch.tap()
        let offline = app.switches["settings.simulateOffline"]
        if !offline.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(offline.waitForExistence(timeout: 5))
        flip(offline)
        XCTAssertEqual(offline.value as? String, "1")
        app.buttons["Done"].tap()

        app.firstLotRow.tap()
        let reason = app.staticTexts["detail.bar.reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 10))
        XCTAssertEqual(reason.label, "Bidding is paused while you're offline.")
        XCTAssertFalse(app.buttons["detail.bid"].isEnabled)
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Settings"].firstMatch.tap()
        if !offline.waitForExistence(timeout: 3) { app.swipeUp() }
        flip(offline)
        app.buttons["Done"].tap()
        app.firstLotRow.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["detail.bid"].isEnabled)
        XCTAssertFalse(app.staticTexts["detail.bar.reason"].exists)
    }

    /// Taps the switch itself. A tap in the middle of the row lands on the label, which doesn't flip it.
    @MainActor
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    @MainActor
    private func openSettingsAndFindRival(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Settings"].firstMatch.tap()
        let rival = app.switches["settings.rival"]
        if !rival.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(rival.waitForExistence(timeout: 5))
        return rival
    }
}
