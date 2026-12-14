import XCTest

final class TheBlockUITests: XCTestCase {
    @MainActor
    func testInventoryListShowsLiveLots() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "off", "-resetLedger", "-skipOnboarding", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        // The Live segment is selected first and counts its lots.
        XCTAssertTrue(app.buttons["Live, 30 vehicles"].waitForExistence(timeout: 5))

        // Tapping the first Live row opens its detail.
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        // On iPhone the lot opens on top of the list with a back button; on iPad it fills the detail column.
        if !XCUIApplication.runsOnIPad {
            XCTAssertTrue(app.navigationBars.buttons["Inventory"].waitForExistence(timeout: 5))
        }
        // The detail screen has the bid button, and the tab bar stays on iPhone.
        let bid = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Place a bid'")).firstMatch
        XCTAssertTrue(bid.waitForExistence(timeout: 5))
        if !XCUIApplication.runsOnIPad { XCTAssertTrue(app.tabBars.firstMatch.exists) }
    }

    /// A failed first load shows the wait, then tries again by itself and the list comes in. Nobody taps.
    @MainActor
    func testAFailedFirstLoadTriesAgainByItself() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-skipOnboarding",
            "-fixedNow", "2026-12-12T15:00:00Z", "-failFirstLoads", "1",
        ]
        app.launch()
        XCTAssertTrue(app.staticTexts["Couldn't load auctions"].waitForExistence(timeout: 10))
        // Two seconds of waiting (the countdown is only up that long, too short to check here), then the load.
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Couldn't load auctions"].exists)
    }

    /// First launch: the welcome screen, a pick of Compact, and the list then shows compact rows.
    /// A second launch goes straight to the list.
    @MainActor
    func testWelcomePickCompactThenListUsesCompactRows() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "off", "-resetLedger", "-resetWelcome", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to The Block"].waitForExistence(timeout: 10))
        let comfortable = app.buttons["welcome.comfortable"]
        XCTAssertTrue(comfortable.exists)
        XCTAssertTrue(comfortable.isSelected, "Comfortable is preselected")
        app.buttons["welcome.compact"].tap()
        app.buttons["welcome.continue"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        let compactRow = app.descendants(matching: .any).matching(identifier: "lotRow.compact").firstMatch
        XCTAssertTrue(compactRow.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "lotRow.comfortable").firstMatch.exists)

        // With the answer saved, the next launch skips the welcome. The saved values are passed in
        // as launch arguments so the test doesn't depend on when UserDefaults reaches the disk.
        app.terminate()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z", "-hasSeenWelcome", "YES", "-browsingView", "compact"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Welcome to The Block"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lotRow.compact").firstMatch.waitForExistence(timeout: 5))
    }
}
