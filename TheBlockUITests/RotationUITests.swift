import XCTest

#if os(iOS)

/// Turning the phone must not throw away open work. On a Pro Max the turn also switches from tabs to
/// the split view; on other phones it only changes the shape, and the same things must hold.
final class RotationUITests: XCTestCase {
    private let arguments = ["-skipOnboarding", "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z"]

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 15))
        return app
    }

    private func rotate(to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        Thread.sleep(forTimeInterval: 2)
    }

    @MainActor
    func testBidSheetAndSteppedAmountSurviveRotation() {
        let app = launch()
        app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).element(boundBy: 0).tap()
        let bid = app.buttons["detail.bid"]
        XCTAssertTrue(bid.waitForExistence(timeout: 15))
        bid.tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let first = confirm.label
        app.buttons["bid.raise"].tap()
        let stepped = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", first), object: confirm)
        XCTAssertEqual(XCTWaiter().wait(for: [stepped], timeout: 5), .completed)
        let steppedLabel = confirm.label

        rotate(to: .landscapeLeft)
        XCTAssertTrue(app.buttons["bid.confirm"].waitForExistence(timeout: 8), "The bid sheet should still be open on its side")
        XCTAssertEqual(app.buttons["bid.confirm"].label, steppedLabel, "The stepped amount should be kept")

        rotate(to: .portrait)
        XCTAssertTrue(app.buttons["bid.confirm"].waitForExistence(timeout: 8), "And still open after turning back")
        XCTAssertEqual(app.buttons["bid.confirm"].label, steppedLabel)
    }

    @MainActor
    func testSearchTextSurvivesRotation() {
        let app = launch()
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 3) { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("bmw")

        rotate(to: .landscapeLeft)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "bmw", "The search text should be kept")

        rotate(to: .portrait)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "bmw")
    }

    @MainActor
    func testFiltersSheetAndChoiceSurviveRotation() {
        let app = launch()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filters'")).firstMatch.tap()
        let sedan = app.buttons["Sedan"]
        XCTAssertTrue(sedan.waitForExistence(timeout: 5))
        sedan.tap()
        XCTAssertTrue(sedan.isSelected)

        rotate(to: .landscapeLeft)
        XCTAssertTrue(app.buttons["Show results"].waitForExistence(timeout: 8), "The Filters sheet should still be open")
        XCTAssertTrue(app.buttons["Sedan"].isSelected, "The chosen body style should be kept")

        app.buttons["Show results"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filters · 1'")).firstMatch.waitForExistence(timeout: 5))
    }
}
#endif
