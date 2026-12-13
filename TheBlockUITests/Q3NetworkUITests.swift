import XCTest

/// Q3 network and edge cases that can run anywhere, fast: fixed clock, no waiting for a lot to end, no files
/// outside the app. The slow or simulator-only checks (a lot ending, a damaged ledger, long clock gaps, the
/// rival) are the exploration scripts in `Q3ExploreUITests` and are described in docs/qa/QA-REPORT.md.
final class Q3NetworkUITests: XCTestCase {
    override func setUpWithError() throws {
        #if os(macOS)
        throw XCTSkip("Written for iPhone and iPad; the Mac was not covered in Q3")
        #endif
        continueAfterFailure = false
    }

    // MARK: Steps

    private func backToList(_ app: XCUIApplication) {
        if !XCUIApplication.runsOnIPad { app.navigationBars.buttons.firstMatch.tap() }
    }

    private func lotRows(_ app: XCUIApplication, matching format: String = "label CONTAINS ', Lot '") -> XCUIElementQuery {
        let predicate = NSPredicate(format: format)
        return XCUIApplication.runsOnIPad ? app.cells.containing(predicate) : app.buttons.matching(predicate)
    }

    /// Opens a lot that offers Buy now. On iPhone that is C-0023 through search; on iPad (where search is
    /// unreliable, see Q2) the list is scrolled until a Buy now row is on screen.
    @MainActor
    private func openLotWithBuyNow(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        if !XCUIApplication.runsOnIPad {
            openLot("C-0023", in: app)
        } else {
            let row = lotRows(app, matching: "label CONTAINS ', Lot ' AND label CONTAINS 'Buy now $'").element(boundBy: 0)
            var swipes = 0
            while !(row.exists && row.isHittable) && swipes < 10 {
                app.inventoryList.swipeUp()
                swipes += 1
            }
            XCTAssertTrue(row.waitForExistence(timeout: 5), "No lot with Buy now found in the list", file: file, line: line)
            row.tap()
        }
        XCTAssertTrue(app.buttons["detail.buyNow"].waitForExistence(timeout: 8), "The lot opened has no Buy now button", file: file, line: line)
    }

    /// Any element at all whose label matches (the label sits on a different element on iPhone and iPad).
    private func anyElement(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    private func showMyBids(_ app: XCUIApplication) {
        app.buttons["My bids"].firstMatch.tap()
    }

    private func showInventory(_ app: XCUIApplication) {
        app.buttons["Inventory"].firstMatch.tap()
    }

    // MARK: Cases

    /// A failed bid leaves nothing in My bids, and a failed Buy now can be tried again and goes through.
    @MainActor
    func testFailedBidSavesNothingAndFailedBuyNowCanBeTriedAgain() {
        let app = XCUIApplication()
        app.launchArguments = Q3.args()
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))

        openSettings(app)
        setSwitch("settings.failNext", on: true, in: app)
        closeSettings(app)

        app.firstLotRow.tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        let failure = app.descendants(matching: .any)["bid.failure"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "The armed request should fail")
        XCTAssertTrue(failure.label.contains("wasn't placed"), "Failure reads \(failure.label)")
        app.buttons["bid.cancel"].tap()
        XCTAssertFalse(app.staticTexts["bid.banner.message"].exists, "No success banner after a failed bid")
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 5), "The Bid button is still there")

        backToList(app)
        showMyBids(app)
        XCTAssertTrue(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 5), "A failed bid is not in My bids")
        showInventory(app)

        openSettings(app)
        setSwitch("settings.failNext", on: true, in: app)
        closeSettings(app)
        openLotWithBuyNow(app)
        app.buttons["detail.buyNow"].tap()
        app.buttons["buynow.confirm"].tap()
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(failure.label.contains("purchase wasn't placed"), "Failure reads \(failure.label)")
        XCTAssertEqual(app.buttons["buynow.confirm"].label, "Try again")
        app.buttons["buynow.confirm"].tap()
        let banner = app.staticTexts["bid.banner.message"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(banner.label.hasPrefix("You bought it for"), "Banner reads \(banner.label)")
    }

    /// Kill the app after a bid and a Buy now, open it again without clearing the ledger: both are still in My bids.
    @MainActor
    func testBidAndBuyNowSurviveAKillAndRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = Q3.args()
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))

        app.firstLotRow.tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        backToList(app)

        openLotWithBuyNow(app)
        app.buttons["detail.buyNow"].tap()
        app.buttons["buynow.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        app.terminate()

        app.launchArguments = Q3.args(resetLedger: false)
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))
        showMyBids(app)
        XCTAssertTrue(anyElement(app, "label CONTAINS 'You bought this car'").waitForExistence(timeout: 5), "The Buy now is in My bids after the relaunch")
        XCTAssertTrue(anyElement(app, "label CONTAINS \"You're winning\"").waitForExistence(timeout: 5), "The bid is in My bids after the relaunch")
    }

    /// Offline: My bids still shows the bid, bidding is paused, and going back online restores the bar.
    @MainActor
    func testOfflineKeepsMyBidsAndBackOnlineRestoresBidding() {
        let app = XCUIApplication()
        app.launchArguments = Q3.args()
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))

        app.firstLotRow.tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        backToList(app)

        openSettings(app)
        setSwitch("settings.simulateOffline", on: true, in: app)
        closeSettings(app)
        XCTAssertTrue(app.offlineBanner.waitForExistence(timeout: 5))

        showMyBids(app)
        XCTAssertTrue(anyElement(app, "label CONTAINS \"You're winning\"").waitForExistence(timeout: 5), "The bid is still listed while offline")
        showInventory(app)

        lotRows(app).element(boundBy: 1).tap()
        let reason = app.staticTexts["detail.bar.reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        XCTAssertEqual(reason.label, "Bidding is paused while you're offline.")
        XCTAssertFalse(app.buttons["detail.bid"].isEnabled)
        backToList(app)

        openSettings(app)
        setSwitch("settings.simulateOffline", on: false, in: app)
        closeSettings(app)
        let bannerGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.offlineBanner)
        XCTAssertEqual(XCTWaiter().wait(for: [bannerGone], timeout: 5), .completed, "The offline banner goes away when the connection is back")
        lotRows(app).element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["detail.bid"].isEnabled)
    }

    /// Reset demo with a bid placed: My bids is empty again and the lot has its Bid button back.
    @MainActor
    func testResetDemoClearsABidAndItsBanner() {
        let app = XCUIApplication()
        app.launchArguments = Q3.args()
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))

        app.firstLotRow.tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        backToList(app)

        openSettings(app)
        resetDemo(app)
        closeSettings(app)

        showMyBids(app)
        XCTAssertTrue(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 5), "Reset clears My bids")
        showInventory(app)
        app.firstLotRow.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 5), "The lot has its Bid button back")
        XCTAssertFalse(app.staticTexts["bid.banner.message"].exists, "No stale banner after a reset")
    }
}
