import XCTest

final class SettingsUITests: XCTestCase {
    private static let fixedNow = "2026-12-12T15:00:00Z"

    /// Flipping "Other bidders" asks first. Cancel leaves it alone; Restart switches it, and the
    /// choice is saved with the ledger, so the next launch still has it.
    @MainActor
    func testOtherBiddersAsksBeforeRestarting() {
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

        let rival = openSettings(andScrollTo: "settings.rival", in: app)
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
        XCTAssertEqual(openSettings(andScrollTo: "settings.rival", in: app).value as? String, "0")
    }

    /// Debug only: "Fail the next request" makes the next bid fail, and Try again then works.
    @MainActor
    func testFailTheNextRequestFailsOneBidThenTryAgainWorks() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "fast", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        let failNext = openSettings(andScrollTo: "settings.failNext", in: app)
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
    func testSimulateOfflinePausesBiddingAndComesBack() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "fast", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", Self.fixedNow]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        let offline = openSettings(andScrollTo: "settings.simulateOffline", in: app)
        flip(offline)
        XCTAssertEqual(offline.value as? String, "1")
        app.buttons["Done"].tap()

        app.firstLotRow.tap()
        let reason = app.staticTexts["detail.bar.reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 10))
        XCTAssertEqual(reason.label, "Bidding is paused while you're offline.")
        XCTAssertFalse(app.buttons["detail.bid"].isEnabled)
        // On iPhone the lot sits on top of the list: go back. On iPad the first nav bar button is the
        // sidebar toggle, which would hide the list that holds Settings, and the list is already there.
        if !XCUIApplication.runsOnIPad { app.navigationBars.buttons.firstMatch.tap() }

        _ = openSettings(andScrollTo: "settings.simulateOffline", in: app)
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
    private func openSettings(andScrollTo identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["Settings"].firstMatch.tap()
        // A switch near the end of the form is not in the hierarchy until it scrolls into view (a tall iPad sheet
        // cuts the form short too). The form is the collection view that holds the first row, which is listed when the sheet opens;
        // swiping from the bottom edge of an iPad sheet would not scroll it.
        let toggle = app.switches[identifier]
        XCTAssertTrue(app.buttons["settings.browsingView"].firstMatch.waitForExistence(timeout: 5))
        // Measured once: the first row scrolls out of the hierarchy, so the form can't be looked up again.
        let formFrame = app.collectionViews.containing(.button, identifier: "settings.browsingView").element.frame
        let screen = app.frame
        func drag(from fromY: Double, to toY: Double) {
            let x = formFrame.midX / screen.width
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: (formFrame.minY + formFrame.height * fromY) / screen.height))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: (formFrame.minY + formFrame.height * toY) / screen.height))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        var swipes = 0
        // isHittable is true for a switch under a short sheet's bottom edge, where a tap would land outside the
        // sheet and close it, so scroll until the switch sits in the upper part of the screen.
        while (!toggle.exists || toggle.frame.midY > app.frame.height * 0.6) && swipes < 5 {
            drag(from: 0.8, to: 0.2)
            swipes += 1
        }
        // A swipe can leave the switch under the sheet's title bar, where its right edge is the Done button.
        let titleBar = app.navigationBars["Settings"]
        if titleBar.exists, toggle.frame.minY < titleBar.frame.maxY + 8 {
            drag(from: 0.4, to: 0.6)
        }
        XCTAssertTrue(toggle.isHittable)
        XCTAssertGreaterThan(toggle.frame.minY, titleBar.frame.maxY, "The switch is clear of the title bar")
        return toggle
    }
}
