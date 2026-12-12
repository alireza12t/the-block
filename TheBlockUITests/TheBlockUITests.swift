import XCTest

final class TheBlockUITests: XCTestCase {
    @MainActor
    func testInventoryListShowsLiveLots() {
        let app = XCUIApplication()
        app.launchArguments = ["-networkProfile", "instant", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 10))
        // The Live segment is selected first and counts its lots.
        XCTAssertTrue(app.buttons["Live, 30 vehicles"].waitForExistence(timeout: 5))

        // Tapping the first Live row opens its detail.
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.navigationBars.buttons["Inventory"].waitForExistence(timeout: 5))
        // The detail screen has the bid button, and its tab bar is hidden.
        let bid = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Place a bid'")).firstMatch
        XCTAssertTrue(bid.waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }
}
