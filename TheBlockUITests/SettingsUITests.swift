import XCTest

final class SettingsUITests: XCTestCase {
    /// Flipping "Other bidders" asks first. Cancel leaves it alone; Restart switches it, and the
    /// choice is still there on the next launch.
    @MainActor
    func testOtherBiddersAsksBeforeRestarting() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))

        let rival = openSettingsAndFindRival(in: app)
        XCTAssertEqual(rival.value as? String, "0")

        flip(rival)
        XCTAssertTrue(app.staticTexts["Turning other bidders on or off restarts the demo auctions and clears your bids."].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertEqual(rival.value as? String, "0", "Cancel leaves the setting as it was")

        flip(rival)
        let restart = app.buttons["Restart"]
        XCTAssertTrue(restart.waitForExistence(timeout: 5))
        restart.tap()
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: rival)
        XCTAssertEqual(XCTWaiter().wait(for: [on], timeout: 5), .completed)

        // Without `-rival`, the next launch reads what Settings saved.
        app.terminate()
        app.launchArguments = ["-networkProfile", "instant", "-skipOnboarding", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        XCTAssertEqual(openSettingsAndFindRival(in: app).value as? String, "1")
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
