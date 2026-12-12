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
