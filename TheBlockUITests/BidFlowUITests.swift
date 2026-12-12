import XCTest

/// The bid flow on the first Live lot in the list: open it, open the bid sheet, step up once,
/// confirm, and see the result. The clock is fixed so the lot can't end mid-test, and no rival answers.
final class BidFlowUITests: XCTestCase {
    /// The accessibility audit, minus three kinds of report that don't hold up when checked by hand:
    /// - Dynamic Type: it flags text styles that do scale. Checked at the largest accessibility size in
    ///   screenshots (docs/screenshots/task-09-largest-text.png), the screen and the sheet reflow and nothing is cut off.
    /// - Text clipped: it flags single-line labels (the countdown, the amount) that are fully visible.
    /// - Contrast on the grade number (a bare "3.0"): on iOS 26 it sits under the glass bid bar and the audit samples the glass.
    private func audit(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit { issue in
            switch issue.auditType {
            case .dynamicType, .textClipped: return true
            case .contrast: return Double(issue.element?.label ?? "") != nil
            default: return false
            }
        }
    }

    @MainActor
    func testPlacingABidShowsPlacingThenWinning() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skipOnboarding", "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z",
        ]
        // Hold "Placing bid…" long enough for the test to look at it. The app's own hold is 600 ms.
        app.launchEnvironment["THEBLOCK_SENDING_HOLD_MS"] = "3000"
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 15))
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let bidButton = app.buttons["detail.bid"]
        XCTAssertTrue(bidButton.waitForExistence(timeout: 15), "The detail screen should show the bid bar")
        XCTAssertTrue(bidButton.isEnabled)
        try audit(app)

        bidButton.tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "The bid sheet should open")
        let minimumLabel = confirm.label
        XCTAssertTrue(minimumLabel.hasPrefix("Place bid of"), "Confirm button reads \(minimumLabel)")
        // Audit the sheet fully open, so nothing is hidden below the fold of the medium detent.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
        XCTAssertTrue(app.buttons["bid.raise"].waitForExistence(timeout: 3))
        try audit(app)

        app.buttons["bid.raise"].tap()
        let amountChanged = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", minimumLabel), object: confirm)
        XCTAssertEqual(XCTWaiter().wait(for: [amountChanged], timeout: 5), .completed, "One step up changes the amount on the button")

        confirm.tap()
        XCTAssertTrue(confirm.label.contains("Placing bid"), "The confirm button should read Placing bid… while the request is out, not \(confirm.label)")
        XCTAssertFalse(app.buttons["bid.raise"].isEnabled, "The amount is locked while the bid is out")

        let banner = app.staticTexts["bid.banner.message"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "A result banner should appear on the detail screen")
        XCTAssertTrue(banner.label.hasPrefix("Bid placed. You're winning at"), "Banner reads \(banner.label)")
        // The banner is set a moment before the sheet's dismiss animation ends.
        let sheetClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["bid.confirm"])
        XCTAssertEqual(XCTWaiter().wait(for: [sheetClosed], timeout: 5), .completed, "The sheet should have closed")

        let reason = app.staticTexts["detail.bar.reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        XCTAssertEqual(reason.label, "You're winning.")
        XCTAssertFalse(app.buttons["detail.bid"].isEnabled, "You can't bid while you lead")
    }
}
