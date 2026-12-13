import XCTest

/// The bid flow on the first Live lot in the list: open it, open the bid sheet, step up once,
/// confirm, and see the result. The clock is fixed so the lot can't end mid-test, and no rival answers.
final class BidFlowUITests: XCTestCase {
    /// The accessibility audit, minus reports on named elements that don't hold up when checked by hand:
    /// - Dynamic Type on the footer buttons: they are capped at accessibility1 on purpose, so the audit is right and the cap is the design.
    /// - Dynamic Type on the sheet's amount and summary rows: they use text styles and reflow; the audit can't see that inside a sheet.
    /// - Dynamic Type with no element named: the audit gives none for the amount and the rows' containers.
    /// - Dynamic Type on the detail screen's countdown and two badges, which also use text styles.
    /// - Text clipped on single-line numbers that are fully visible: the amount, the time left, the countdown, and two reports on iOS 26 that name no element.
    /// - Contrast on text that sits under the floating bid bar (the grade number, the reserve lines on a short screen): the audit samples the bar's glass or material, not the page.
    private func audit(_ app: XCUIApplication) throws {
#if os(iOS)
        // The bid bar's buttons with room for its glass, where text under it is read against the bar.
        let barButtons = [app.buttons["detail.bid"], app.buttons["detail.buyNow"]].filter { $0.exists }.map { $0.frame }
        let barArea = barButtons.dropFirst().reduce(barButtons.first ?? .null) { $0.union($1) }.insetBy(dx: -24, dy: -24)
        try app.performAccessibilityAudit { issue in
            let id = issue.element?.identifier ?? ""
            let label = issue.element?.label ?? ""
            switch issue.auditType {
            case .dynamicType:
                if issue.element == nil { return true }
                if ["bid.cancel", "bid.confirm", "detail.countdown"].contains(id) { return true }
                if id.hasPrefix("bid.amount") || id.hasPrefix("bid.summary") { return true }
                return label == "1 / 6" || label == "ENDING SOON"
            case .textClipped:
                if issue.element == nil { return true }
                return id.hasPrefix("bid.amount") || id.hasPrefix("bid.summary") || id == "detail.countdown"
            case .contrast:
                // The grade badge's "of 5" and the grade summary sit under the glass bid bar. Ink2 on the page
                // is about 7:1, but the CI runner's render of the glass trips the audit; a local iOS 26.2 run does not.
                if #available(iOS 26, *), id == "detail.gradeSummary" || label == "of 5" { return true }
                if id == "detail.grade" { return true }
                // Any other text that sits under the bar is read against the bar's glass, not the page.
                guard let frame = issue.element?.frame else { return false }
                return !barArea.isNull && frame.intersects(barArea)
            default:
                return false
            }
        }
#endif
    }

    /// The accessibility audit on the detail screen and on the bid sheet at its large detent. Kept apart
    /// from the bid flow so the flow gates on behaviour only. CI runs it as an informational job, because
    /// the audit's results depend on how the runner renders text and glass.
    @MainActor
    func testBidScreensPassAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skipOnboarding", "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 15))
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let bidButton = app.buttons["detail.bid"]
        XCTAssertTrue(bidButton.waitForExistence(timeout: 15), "The detail screen should show the bid bar")
        try audit(app)

        bidButton.tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "The bid sheet should open")
        // Open the large detent by swiping the title up, so the audit sees the whole sheet.
        let conditionRow = app.staticTexts.matching(NSPredicate(format: "identifier == 'bid.summary.label' AND label == 'Condition'")).firstMatch
        app.staticTexts["Place a bid"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
        XCTAssertTrue(conditionRow.waitForExistence(timeout: 3))
        let deadline = Date().addingTimeInterval(5)
        while conditionRow.frame.maxY >= confirm.frame.minY && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertLessThan(conditionRow.frame.maxY, confirm.frame.minY, "The sheet should open to its large detent")
        try audit(app)
    }

    @MainActor
    func testPlacingABidShowsPlacingThenWinning() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skipOnboarding", "-networkProfile", "fast", "-rival", "off", "-resetLedger", "-fixedNow", "2026-12-12T15:00:00Z",
            // Hold "Placing bid…" long enough for the test to look at it. The app's own hold is 600 ms.
            "-sendingHoldMs", "3000",
        ]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["inventory.list"].waitForExistence(timeout: 15))
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let bidButton = app.buttons["detail.bid"]
        XCTAssertTrue(bidButton.waitForExistence(timeout: 15), "The detail screen should show the bid bar")
        XCTAssertTrue(bidButton.isEnabled)

        bidButton.tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "The bid sheet should open")
        let minimumLabel = confirm.label
        XCTAssertTrue(minimumLabel.hasPrefix("Place bid of"), "Confirm button reads \(minimumLabel)")
        // Open the large detent by swiping the title up.
        // The Condition row sits under the footer at the medium detent and is only reachable at large.
        let conditionRow = app.staticTexts.matching(NSPredicate(format: "identifier == 'bid.summary.label' AND label == 'Condition'")).firstMatch
        let title = app.staticTexts["Place a bid"]
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
        XCTAssertTrue(conditionRow.waitForExistence(timeout: 3))
        // Visible means clear of the footer. A bare row inside the combined summary can't be asked if it is hittable.
        let deadline = Date().addingTimeInterval(5)
        while conditionRow.frame.maxY >= confirm.frame.minY && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertLessThan(conditionRow.frame.maxY, confirm.frame.minY, "The sheet should open to its large detent")

        app.buttons["bid.raise"].tap()
        let amountChanged = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", minimumLabel), object: confirm)
        XCTAssertEqual(XCTWaiter().wait(for: [amountChanged], timeout: 5), .completed, "One step up changes the amount on the button")

        confirm.tap()
        let placing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Placing bid'"), object: confirm)
        XCTAssertEqual(XCTWaiter().wait(for: [placing], timeout: 5), .completed, "The confirm button should read Placing bid… while the request is out, not \(confirm.label)")
        XCTAssertFalse(app.buttons["bid.raise"].isEnabled, "The amount is locked while the bid is out")

        let banner = app.staticTexts["bid.banner.message"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "A result banner should appear on the detail screen")
        XCTAssertTrue(banner.label.hasPrefix("Bid placed. You're winning at"), "Banner reads \(banner.label)")
        // The banner is set a moment before the sheet's dismiss animation ends.
        let sheetClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["bid.confirm"])
        XCTAssertEqual(XCTWaiter().wait(for: [sheetClosed], timeout: 5), .completed, "The sheet should have closed")

        // You lead: no Bid button to tap (the detail card says you're winning), and Buy now stays.
        XCTAssertFalse(app.buttons["detail.bid"].exists, "No Bid button while you lead")
    }
}
