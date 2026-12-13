import XCTest

#if os(iOS)

/// The iPad layout: the list is open on launch in every size and turn, My bids is one tap away,
/// and picking a lot leaves its Bid button reachable. These skip on iPhone, which uses tabs.
final class IPadLayoutUITests: XCTestCase {
    private let arguments = ["-skipOnboarding", "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z"]

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The split view layout is for iPad")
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
        return app
    }

    private func rotate(to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        Thread.sleep(forTimeInterval: 2)
    }

    @MainActor
    private func assertListVisibleWithMyBids(_ app: XCUIApplication, _ context: String) {
        let list = app.descendants(matching: .any)["inventory.list"]
        XCTAssertTrue(list.waitForExistence(timeout: 15), "The list should exist \(context)")
        XCTAssertTrue(app.firstLotRow.waitForExistence(timeout: 5), "A lot row should show \(context)")
        XCTAssertTrue(app.firstLotRow.isHittable, "The first lot should be on screen \(context)")
        XCTAssertTrue(app.segmentedControls["shell.sections"].buttons["My bids"].exists, "My bids should be one tap away \(context)")
    }

    @MainActor
    func testListIsVisibleOnLaunchInPortraitAndLandscape() {
        let app = launch()
        assertListVisibleWithMyBids(app, "on launch in portrait")
        XCTAssertTrue(app.staticTexts["Select a car"].exists, "The detail column should say what to do")

        rotate(to: .landscapeLeft)
        assertListVisibleWithMyBids(app, "in landscape")

        rotate(to: .portrait)
        assertListVisibleWithMyBids(app, "after turning back")
    }

    @MainActor
    func testPickingALotLeavesTheBidButtonReachable() {
        let app = launch()
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let bid = app.buttons["detail.bid"]
        XCTAssertTrue(bid.waitForExistence(timeout: 10))
        XCTAssertTrue(bid.isHittable, "Nothing should cover the Bid button after picking a lot")
    }

    @MainActor
    func testSwitchingToMyBidsClosesTheOpenLot() {
        let app = launch()
        let row = app.firstLotRow
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10))

        app.segmentedControls["shell.sections"].buttons["My bids"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["detail.bid"].exists, "The lot from Inventory should not stay open under My bids")
        XCTAssertTrue(app.staticTexts["Select a car"].exists)
    }
}
#endif
