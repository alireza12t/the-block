import XCTest

/// Q3 exploration scripts. They look, time and take screenshots; they only fail when a step can't run.
/// Skipped unless `Q3_EXPLORE` is set. Findings are written up in docs/qa/QA-REPORT.md.
final class Q3ExploreUITests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(Q3.explores, "Set Q3_EXPLORE to run the exploration scripts")
        continueAfterFailure = false
    }

    // MARK: Profiles

    /// Cold launches under one profile: how long until the list shows, and does the load ever fail.
    @MainActor
    private func coldLaunches(profile: String, count: Int) {
        var times: [Double] = []
        var failures = 0
        for i in 0..<count {
            let app = XCUIApplication()
            app.launchArguments = Q3.args(profile: profile)
            app.launch()
            let start = Date()
            let loaded = app.inventoryList.waitForExistence(timeout: 12)
            let failed = app.staticTexts["Couldn't load auctions"].exists
            let t = Date().timeIntervalSince(start)
            if loaded { times.append(t) }
            if failed {
                failures += 1
                if failures == 1 { Q3.shot("\(profile)-load-failed") }
                // Retry until it loads.
                var retries = 0
                while app.buttons["inventory.retry"].exists && retries < 8 {
                    app.buttons["inventory.retry"].tap()
                    retries += 1
                    _ = self.eventually(4) { app.inventoryList.exists || !app.buttons["inventory.retry"].exists || app.staticTexts["Couldn't load auctions"].exists }
                    RunLoop.current.run(until: Date().addingTimeInterval(1.5))
                }
                Q3.note("\(profile) launch \(i): load failed, retried \(retries) time(s), list shows now: \(app.inventoryList.exists)")
            }
            app.terminate()
        }
        Q3.note("\(profile): \(count) cold launches, list after \(times.map { String(format: "%.1f", $0) }) s after launch() returned, \(failures) load failure(s)")
    }

    @MainActor func testE01ProfileColdLaunchFast() { coldLaunches(profile: "fast", count: 4) }
    @MainActor func testE01ProfileColdLaunchRealistic() { coldLaunches(profile: "realistic", count: 6) }
    @MainActor func testE01ProfileColdLaunchUnreliable() { coldLaunches(profile: "unreliable", count: 10) }

    /// Place a bid on each of the first rows, under one profile. Counts failures, times the answer,
    /// and checks that a failed bid is not in My bids.
    @MainActor
    private func bidRun(profile: String, lots: Int) {
        let app = XCUIApplication()
        app.launchArguments = Q3.args(profile: profile)
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 15))
        var placed = 0, failed = 0
        var times: [Double] = []
        var shotFailure = false
        for i in 0..<lots {
            let row = app.lotRow(at: i)
            guard row.waitForExistence(timeout: 8) else { Q3.note("\(profile): no row \(i)"); break }
            row.tap()
            let bid = app.buttons["detail.bid"]
            guard bid.waitForExistence(timeout: 8) else { Q3.note("\(profile): lot \(i) has no bid button"); break }
            bid.tap()
            let confirm = app.buttons["bid.confirm"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            let start = Date()
            confirm.tap()
            let banner = app.staticTexts["bid.banner.message"]
            let failure = app.descendants(matching: .any)["bid.failure"]
            _ = self.eventually(10) { banner.exists || failure.exists }
            let t = Date().timeIntervalSince(start)
            if banner.exists {
                placed += 1; times.append(t)
            } else if failure.exists {
                failed += 1
                Q3.note("\(profile): lot \(i) failed after \(String(format: "%.1f", t)) s: \(failure.label)")
                if !shotFailure { Q3.shot("\(profile)-bid-failed"); shotFailure = true }
                // Try again until it goes through.
                var tries = 0
                while app.descendants(matching: .any)["bid.failure"].exists && tries < 6 {
                    app.buttons["bid.confirm"].tap()
                    tries += 1
                    _ = self.eventually(8) { banner.exists || app.descendants(matching: .any)["bid.failure"].exists }
                    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
                }
                if banner.exists { placed += 1 }
                Q3.note("\(profile): lot \(i) went through after \(tries) retries: \(banner.exists)")
                if !banner.exists { app.buttons["bid.cancel"].tap() }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(1.0))
            app.navigationBars.buttons.firstMatch.tap()
        }
        Q3.note("\(profile): \(lots) lots tried, \(placed) placed, \(failed) first-try failures, answer times \(times.map { String(format: "%.1f", $0) })")
        // My bids should list exactly the placed ones.
        app.tabBars.buttons["My bids"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).count
        Q3.note("\(profile): My bids shows \(rows) row(s), \(placed) bid(s) were reported placed")
        Q3.shot("\(profile)-mybids-after-run")
    }

    @MainActor func testE02BidsFast() { bidRun(profile: "fast", lots: 3) }
    @MainActor func testE02BidsRealistic() { bidRun(profile: "realistic", lots: 6) }
    @MainActor func testE02BidsUnreliable() { bidRun(profile: "unreliable", lots: 6) }

    // MARK: Offline

    /// Simulate offline: what the inventory, a lot and My bids show, a pull to refresh while offline,
    /// and what comes back when the switch goes off.
    @MainActor
    func testE03OfflineBrowseAndBackOnline() {
        let app = launch(Q3.args())
        // A bid first, so My bids has something to show offline.
        app.lotRow(at: 0).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()

        openSettings(app)
        setSwitch("settings.simulateOffline", on: true, in: app)
        Q3.shot("offline-settings")
        closeSettings(app)
        Q3.note("offline: banner on inventory: \(app.offlineBanner.waitForExistence(timeout: 3))")
        Q3.shot("offline-inventory")

        // Pull to refresh while offline.
        let list = app.inventoryList
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        Q3.shot("offline-after-pull-to-refresh")
        Q3.note("offline: refresh-failed notice visible after pull: \(app.staticTexts["Couldn't refresh. Showing the last loaded auctions."].exists)")

        // A lot that has no bid from us: the bar says bidding is paused.
        app.lotRow(at: 1).tap()
        _ = app.staticTexts["detail.bar.reason"].waitForExistence(timeout: 5)
        Q3.note("offline: detail reason: \(app.staticTexts["detail.bar.reason"].label), bid enabled: \(app.buttons["detail.bid"].isEnabled), buy-now button exists: \(app.buttons["detail.buyNow"].exists)")
        Q3.shot("offline-detail")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["My bids"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("offline-mybids")
        app.tabBars.buttons["Inventory"].tap()

        openSettings(app)
        setSwitch("settings.simulateOffline", on: false, in: app)
        closeSettings(app)
        let gone = self.eventually(5) { !app.offlineBanner.exists }
        Q3.note("online again: banner gone \(gone)")
        Q3.shot("online-again-inventory")
        app.lotRow(at: 1).tap()
        Q3.note("online again: bid enabled \(app.buttons["detail.bid"].waitForExistence(timeout: 5) && app.buttons["detail.bid"].isEnabled)")
        Q3.shot("online-again-detail")
    }

    // MARK: Failure hooks

    /// Fail the next request on a bid, cancel the sheet, and check nothing was saved; then the same for
    /// Buy now, and for the two debug switches together.
    @MainActor
    func testE04FailNextBidAndBuyNow() {
        let app = launch(Q3.args())
        openSettings(app)
        setSwitch("settings.failNext", on: true, in: app)
        closeSettings(app)
        app.lotRow(at: 0).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        let failure = app.descendants(matching: .any)["bid.failure"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        Q3.note("failNext bid: \(failure.label)")
        Q3.shot("failnext-bid-sheet")
        app.buttons["bid.cancel"].tap()
        _ = app.buttons["detail.bid"].waitForExistence(timeout: 3)
        Q3.note("after cancel: banner exists \(app.staticTexts["bid.banner.message"].exists); bid button exists \(app.buttons["detail.bid"].exists)")
        Q3.shot("failnext-bid-after-cancel")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["My bids"].tap()
        Q3.note("My bids after a failed bid: empty state \(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 3))")
        Q3.shot("failnext-mybids")
        app.tabBars.buttons["Inventory"].tap()

        // Buy now on C-0023 (Buy now $8,500), with the switch armed again.
        openSettings(app)
        setSwitch("settings.failNext", on: true, in: app)
        closeSettings(app)
        openLot("C-0023", in: app)
        XCTAssertTrue(app.buttons["detail.buyNow"].waitForExistence(timeout: 5))
        app.buttons["detail.buyNow"].tap()
        app.buttons["buynow.confirm"].tap()
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        Q3.note("failNext buy now: \(failure.label); confirm button label: \(app.buttons["buynow.confirm"].label)")
        Q3.shot("failnext-buynow-sheet")
        app.buttons["buynow.confirm"].tap()
        let banner = app.staticTexts["bid.banner.message"]
        Q3.note("buy now try again worked: \(banner.waitForExistence(timeout: 10)) \(banner.exists ? banner.label : "")")
        Q3.shot("failnext-buynow-after-retry")
    }

    // MARK: Rival

    /// Rival on, live clock: B-0040 answers, outbid banner, My bids badge, then Other bidders off and on again.
    @MainActor
    func testE05RivalOnOffOnB0040() {
        let app = launch(Q3.args(rival: "on", fixedNow: nil))
        let began = Date()
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        let placedAt = Date()
        Q3.shot("rival-after-bid")
        let outbid = app.descendants(matching: .any)["outbid.banner"]
        let got = outbid.waitForExistence(timeout: 20)
        Q3.note("rival: outbid banner after \(String(format: "%.1f", Date().timeIntervalSince(placedAt))) s (bid at +\(String(format: "%.0f", placedAt.timeIntervalSince(began))) s): \(got)")
        Q3.shot("rival-outbid-on-lot")
        let outbidCard = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'outbid'")).allElementsBoundByIndex.map { $0.label }
        Q3.note("rival: texts with 'outbid' on the lot: \(outbidCard)")
        // The bid button comes back; bid again.
        if app.buttons["detail.bid"].waitForExistence(timeout: 3) {
            Q3.note("rival: Bid button after outbid: \(app.buttons["detail.bid"].label)")
            app.buttons["detail.bid"].tap()
            app.buttons["bid.confirm"].tap()
            _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
            Q3.shot("rival-second-bid")
        }
        app.navigationBars.buttons.firstMatch.tap()
        Q3.note("rival: tab labels \(app.tabBars.buttons.allElementsBoundByIndex.map { $0.label })")
        Q3.shot("rival-inventory-after")
        app.tabBars.buttons.element(boundBy: 1).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("rival-mybids")

        // Toggle other bidders off mid-auction.
        app.tabBars.buttons.element(boundBy: 0).tap()
        openSettings(app)
        setSwitch("settings.rival", on: false, in: app, verify: false)
        Q3.shot("rival-off-confirm")
        app.buttons["Restart"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        closeSettings(app)
        Q3.shot("rival-off-after-restart")
        Q3.note("rival off: notice or banner present: \(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'restart'")).count)")
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        let quiet = !outbid.waitForExistence(timeout: 14)
        Q3.note("rival off: no outbid after 14 s: \(quiet)")
        Q3.shot("rival-off-after-wait")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        openSettings(app)
        setSwitch("settings.rival", on: true, in: app, verify: false)
        app.buttons["Restart"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        closeSettings(app)
        app.tabBars.buttons.element(boundBy: 1).tap()
        Q3.note("rival on again: My bids empty \(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 3))")
        Q3.shot("rival-on-again-mybids")
    }

    // MARK: A lot ending while a sheet is open

    @MainActor private func countdownLabels(_ app: XCUIApplication) -> String {
        app.staticTexts.matching(NSPredicate(format: "identifier == 'bid.summary.value'")).allElementsBoundByIndex.map { $0.label }.joined(separator: " | ")
    }

    /// B-0040 ends 3 minutes after the demo starts. Open its bid sheet, step the amount up, and watch what the sheet does at the end.
    @MainActor
    func testE06LotEndsWhileBidSheetIsOpen() {
        let app = launch(Q3.args(fixedNow: nil))
        let began = Date()
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        XCTAssertTrue(app.buttons["bid.confirm"].waitForExistence(timeout: 5))
        app.buttons["bid.raise"].tap()
        Q3.shot("end-sheet-start")
        var endedAt: Double?
        while Date().timeIntervalSince(began) < 215 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            let elapsed = Date().timeIntervalSince(began)
            if endedAt == nil, app.staticTexts["bid.reason"].exists || app.descendants(matching: .any)["bid.reason"].exists {
                endedAt = elapsed
                Q3.note("end sheet: reason line appeared at +\(String(format: "%.1f", elapsed)) s: \(app.descendants(matching: .any)["bid.reason"].label)")
                Q3.shot("end-sheet-after-end")
                Q3.note("end sheet: confirm enabled \(app.buttons["bid.confirm"].isEnabled), confirm label \(app.buttons["bid.confirm"].label), summary \(countdownLabels(app))")
                break
            }
            if abs(elapsed - 150) < 0.5 { Q3.shot("end-sheet-before-end"); Q3.note("end sheet: at +150 s summary \(countdownLabels(app))") }
        }
        if endedAt == nil { Q3.note("end sheet: no reason line by +215 s; summary \(countdownLabels(app))"); Q3.shot("end-sheet-no-change") }
        // Close the sheet and look at the detail screen.
        if app.buttons["bid.cancel"].exists { app.buttons["bid.cancel"].tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("end-detail-after")
        Q3.note("end detail: bid button exists \(app.buttons["detail.bid"].exists)")
        app.navigationBars.buttons.firstMatch.tap()
        Q3.shot("end-inventory-after")
    }

    /// Tap Place bid in the last second, so the bid is on its way when the lot ends (realistic network).
    @MainActor
    func testE07BidInTheLastSecond() {
        let app = launch(Q3.args(profile: "realistic", fixedNow: nil))
        let began = Date()
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        XCTAssertTrue(app.buttons["bid.confirm"].waitForExistence(timeout: 5))
        // The sheet's countdown has no seconds. In E06 the lot closed 177.4 s after `began`, so tap just before that.
        let tapAt = Double(Q3.env["Q3_TAP_AT"] ?? "") ?? 176.6
        var tapped = false
        while Date().timeIntervalSince(began) < 215 {
            let elapsed = Date().timeIntervalSince(began)
            if elapsed >= tapAt {
                app.buttons["bid.confirm"].tap()
                tapped = true
                Q3.note("last second: tapped confirm at +\(String(format: "%.1f", elapsed)) s")
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertTrue(tapped)
        let tappedAt = Date()
        let failure = app.descendants(matching: .any)["bid.failure"]
        let banner = app.staticTexts["bid.banner.message"]
        _ = self.eventually(8) { failure.exists || banner.exists }
        Q3.note("last second: after \(String(format: "%.1f", Date().timeIntervalSince(tappedAt))) s failure=\(failure.exists ? failure.label : "none") banner=\(banner.exists ? banner.label : "none")")
        Q3.shot("last-second-result")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        Q3.shot("last-second-result-2s")
        Q3.note("last second: sheet still open \(app.buttons["bid.confirm"].exists); detail bar texts \(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'ended' OR label CONTAINS[c] 'won' OR label CONTAINS[c] 'winning' OR label CONTAINS[c] 'lost'")).allElementsBoundByIndex.map { $0.label })")
        if app.buttons["bid.cancel"].exists { app.buttons["bid.cancel"].tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("last-second-detail")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons.element(boundBy: 1).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("last-second-mybids")
    }

    // MARK: Buy now sheet while the lot ends

    /// Writes a ledger whose anchor makes D-0014 (Hyundai Santa Fe, Buy now $25,500) end in 3 minutes.
    @MainActor
    private func writeLedger(anchorSecondsAgo: Double, rival: Bool = false, actionsJSON: String = "[]", file: String = "ledger.json") -> Bool {
        let anchor = Q3Container.seconds(Date().addingTimeInterval(-anchorSecondsAgo))
        let json = "{\"schemaVersion\":1,\"anchor\":\(anchor),\"actions\":\(actionsJSON),\"rivalEnabled\":\(rival)}"
        return Q3Container.write(file, Data(json.utf8))
    }

    @MainActor
    func testE08LotEndsWhileBuyNowSheetIsOpen() {
        // Start the app once so its folder exists, then replace the ledger.
        let first = launch(Q3.args(fixedNow: nil))
        first.terminate()
        Q3Container.clean()
        XCTAssertTrue(writeLedger(anchorSecondsAgo: 7200), "could not write the ledger into the simulator")
        let app = launch(Q3.args(fixedNow: nil, resetLedger: false))
        let began = Date()
        Q3.note("buy now end: files \(Q3Container.list())")
        openLot("D-0014", in: app)
        XCTAssertTrue(app.buttons["detail.buyNow"].waitForExistence(timeout: 5))
        Q3.shot("buynow-end-detail")
        app.buttons["detail.buyNow"].tap()
        XCTAssertTrue(app.buttons["buynow.confirm"].waitForExistence(timeout: 5))
        Q3.shot("buynow-end-sheet-start")
        var seen = false
        while Date().timeIntervalSince(began) < 215 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            let elapsed = Date().timeIntervalSince(began)
            if app.descendants(matching: .any)["bid.reason"].exists {
                seen = true
                Q3.note("buy now end: reason appeared at +\(String(format: "%.1f", elapsed)) s: \(app.descendants(matching: .any)["bid.reason"].label); confirm enabled \(app.buttons["buynow.confirm"].isEnabled)")
                Q3.shot("buynow-end-sheet-after")
                break
            }
        }
        if !seen { Q3.note("buy now end: no reason by +215 s"); Q3.shot("buynow-end-sheet-none") }
        if app.buttons["bid.cancel"].exists { app.buttons["bid.cancel"].tap() } else if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("buynow-end-detail-after")
    }

    // MARK: Reset demo

    /// Reset demo right after a bid: the sheet is held on "Placing bid..." (the answer is already in), the sheet is
    /// swiped away, and Reset runs before the hold ends.
    @MainActor
    func testE09ResetWhileBidIsHeld() {
        let app = launch(Q3.args(extra: ["-sendingHoldMs", "9000"]))
        app.lotRow(at: 0).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        Q3.shot("reset-held-1-sending")
        // Swipe the sheet down while it is still sending.
        let title = app.staticTexts["Place a bid"]
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.note("reset held: sheet still open after swipe: \(app.buttons["bid.confirm"].exists)")
        Q3.shot("reset-held-2-after-swipe")
        if app.buttons["bid.confirm"].exists { Q3.note("reset held: could not dismiss the sheet while sending; stopping"); return }
        Q3.note("reset held: detail bar after swipe: bid button \(app.buttons["detail.bid"].exists) label \(app.buttons["detail.bid"].label)")
        app.navigationBars.buttons.firstMatch.tap()
        openSettings(app)
        resetDemo(app)
        closeSettings(app)
        Q3.shot("reset-held-3-after-reset")
        // Let the hold finish, then look at the lot and My bids.
        RunLoop.current.run(until: Date().addingTimeInterval(9))
        Q3.shot("reset-held-4-after-hold-list")
        app.lotRow(at: 0).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.note("reset held: banner on lot \(app.staticTexts["bid.banner.message"].exists ? app.staticTexts["bid.banner.message"].label : "none"); bid button \(app.buttons["detail.bid"].exists)")
        Q3.shot("reset-held-5-lot")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons.element(boundBy: 1).tap()
        Q3.note("reset held: My bids empty \(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 3))")
        Q3.shot("reset-held-6-mybids")
    }

    /// Reset after an outbid: banner and badge must go. Live clock, rival on.
    @MainActor
    func testE09bResetAfterOutbid() {
        let app = launch(Q3.args(rival: "on", fixedNow: nil))
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 20))
        app.navigationBars.buttons.firstMatch.tap()
        Q3.shot("reset-outbid-1-before")
        openSettings(app)
        resetDemo(app)
        closeSettings(app)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.note("reset outbid: outbid banner still there \(app.descendants(matching: .any)["outbid.banner"].exists)")
        Q3.shot("reset-outbid-2-after")
        app.tabBars.buttons.element(boundBy: 1).tap()
        Q3.shot("reset-outbid-3-mybids")
        Q3.note("reset outbid: My bids empty \(app.descendants(matching: .any)["myBids.empty"].waitForExistence(timeout: 3)); tab bar values \(app.tabBars.buttons.allElementsBoundByIndex.map { "\($0.label)=\(String(describing: $0.value))" })")
    }

    // MARK: Persistence

    @MainActor
    private func bidOn(_ lot: String, in app: XCUIApplication) {
        openLot(lot, in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        app.navigationBars.buttons.firstMatch.tap()
        if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }
    }

    @MainActor
    private func myBidsRows(_ app: XCUIApplication) -> [String] {
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        app.tabBars.buttons.element(boundBy: 1).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS ', Lot '")).allElementsBoundByIndex.map { $0.label }
        return rows
    }

    /// Kill and relaunch at three moments: after bids, while the answer is held on the sheet, and with a request on its way.
    @MainActor
    func testE10KillAndRelaunch() {
        let app = launch(Q3.args())
        bidOn("A-0026", in: app)
        openLot("C-0023", in: app)
        app.buttons["detail.buyNow"].tap()
        app.buttons["buynow.confirm"].tap()
        _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        app.terminate()
        Q3.note("kill after bid + buy now: files \(Q3Container.list()); ledger \(Q3Container.read("ledger-fixedNow.json") ?? "nil")")
        let again = launch(Q3.args(resetLedger: false))
        let rows = myBidsRows(again)
        Q3.note("relaunch: My bids rows \(rows.count): \(rows.map { String($0.prefix(60)) })")
        Q3.shot("persist-relaunch-mybids")
        again.terminate()

        // Killed while the sheet holds "Placing bid..." (the bid is already accepted by then).
        let held = launch(Q3.args(extra: ["-sendingHoldMs", "9000"]))
        held.lotRow(at: 1).tap()
        held.buttons["detail.bid"].tap()
        held.buttons["bid.confirm"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        Q3.shot("persist-held-before-kill")
        held.terminate()
        Q3.note("kill during hold: ledger actions \(Q3Container.read("ledger-fixedNow.json")?.components(separatedBy: "\"vehicleID\"").count ?? -1) (count of vehicleID fields +1)")
        let afterHeld = launch(Q3.args(resetLedger: false))
        let heldRows = myBidsRows(afterHeld)
        Q3.note("relaunch after hold kill: My bids rows \(heldRows.count)")
        Q3.shot("persist-held-after-relaunch")
        afterHeld.terminate()

        // Killed 0.15 s after tapping confirm on a realistic network: the request has not arrived yet.
        let flight = launch(Q3.args(profile: "realistic", extra: []))
        flight.lotRow(at: 2).tap()
        flight.buttons["detail.bid"].tap()
        flight.buttons["bid.confirm"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        flight.terminate()
        let fileCount = Q3Container.read("ledger-fixedNow.json")?.components(separatedBy: "\"vehicleID\"").count ?? -1
        let afterFlight = launch(Q3.args(resetLedger: false))
        let flightRows = myBidsRows(afterFlight)
        Q3.note("kill with request in flight: file had \(fileCount - 1) action(s); relaunch My bids rows \(flightRows.count)")
        Q3.shot("persist-flight-after-relaunch")
    }

    @MainActor
    func testE10bDamagedLedgerFiles() {
        let base = launch(Q3.args())
        base.terminate()
        let valid = "{\"schemaVersion\":1,\"anchor\":818780400,\"actions\":[{\"bid\":{\"amount\":7500,\"at\":818780400,\"vehicleID\":\"07e6b39c-da56-4979-93b3-af10e339502d\"}}],\"rivalEnabled\":false}"
        let variants: [(String, Data)] = [
            ("garbage", Data([0x6e, 0x6f, 0x74, 0x20, 0x6a, 0x73, 0x6f, 0x6e, 0x00, 0x01, 0xff])),
            ("empty", Data()),
            ("truncated", Data(valid.prefix(70).utf8)),
            ("wrongShape", Data("{\"foo\":1}".utf8)),
            ("arrayRoot", Data("[1,2,3]".utf8)),
            ("futureSchema", Data(valid.replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":2,\"newThing\":{\"a\":1}").utf8)),
            ("nullAnchor", Data(valid.replacingOccurrences(of: "818780400,\"actions", with: "null,\"actions").utf8)),
            ("stringAnchor", Data(valid.replacingOccurrences(of: "\"anchor\":818780400", with: "\"anchor\":\"yesterday\"").utf8)),
            ("bogusActions", Data(valid.replacingOccurrences(of: "\"amount\":7500", with: "\"amount\":-500").utf8)),
            ("unknownLot", Data(valid.replacingOccurrences(of: "07e6b39c-da56-4979-93b3-af10e339502d", with: "no-such-lot").utf8)),
            ("legacyNoRival", Data(valid.replacingOccurrences(of: ",\"rivalEnabled\":false", with: "").utf8)),
            ("negativeSchema", Data(valid.replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":-3").utf8)),
        ]
        for (name, bytes) in variants {
            Q3Container.clean()
            XCTAssertTrue(Q3Container.write("ledger-fixedNow.json", bytes))
            let app = XCUIApplication()
            app.launchArguments = Q3.args(resetLedger: false)
            app.launch()
            let alive = app.inventoryList.waitForExistence(timeout: 12)
            let notices = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'saved bids' OR label CONTAINS 'Auctions restarted'")).allElementsBoundByIndex.map { $0.label }
            let files = Q3Container.list()
            let aside = files.first { $0.hasPrefix("ledger-damaged") }
            let asideSame = aside.flatMap { Q3Container.read($0) } == String(decoding: bytes, as: UTF8.self)
            Q3.note("variant \(name): list shown \(alive); notices \(notices); files \(files); moved-aside copy identical to the original: \(asideSame)")
            Q3.shot("persist-variant-\(name)")
            if alive, name == "bogusActions" || name == "unknownLot" || name == "legacyNoRival" || name == "negativeSchema" || name == "futureSchema" {
                let rows = myBidsRows(app)
                Q3.note("variant \(name): My bids rows \(rows.map { String($0.prefix(50)) })")
            }
            app.terminate()
        }
        // A file that cannot be read at all.
        Q3Container.clean()
        XCTAssertTrue(Q3Container.write("ledger-fixedNow.json", Data(valid.utf8)))
        if let folder = Q3Container.supportFolder() {
            try? FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.appendingPathComponent("ledger-fixedNow.json").path)
        }
        let app = XCUIApplication()
        app.launchArguments = Q3.args(resetLedger: false)
        app.launch()
        let alive = app.inventoryList.waitForExistence(timeout: 12)
        let notices = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'saved bids'")).allElementsBoundByIndex.map { $0.label }
        Q3.note("variant unreadable: list shown \(alive); notices \(notices); files \(Q3Container.list())")
        Q3.shot("persist-variant-unreadable")
        app.terminate()
        if let folder = Q3Container.supportFolder() {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: folder.appendingPathComponent("ledger-fixedNow.json").path)
        }
        Q3Container.clean()
    }

    // MARK: A long gap

    /// The clock jumps forward between launches (`-fixedNow`): some lots ended, then many, then everything.
    @MainActor
    func testE11LongGaps() {
        let f0 = Date(timeIntervalSinceReferenceDate: 818780400)
        func iso(_ offset: TimeInterval) -> String { ISO8601DateFormatter().string(from: f0.addingTimeInterval(offset)) }
        let first = launch(Q3.args())
        bidOn("A-0026", in: first)      // ends at +3 min
        bidOn("A-0025", in: first)      // ends at +63 min
        openLot("D-0014", in: first)    // Buy now, ends at +2h03
        first.buttons["detail.buyNow"].tap()
        first.buttons["buynow.confirm"].tap()
        _ = first.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        first.terminate()

        for (label, offset) in [("plus5min", 300.0), ("plus2h30", 9000.0), ("minus1h", -3600.0), ("plus5days", 5 * 86400.0), ("back5days", 0.0)] {
            let app = XCUIApplication()
            app.launchArguments = Q3.args(fixedNow: iso(offset), resetLedger: false)
            app.launch()
            XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 12))
            RunLoop.current.run(until: Date().addingTimeInterval(1))
            let notices = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Auctions restarted' OR label CONTAINS 'earlier bids'")).allElementsBoundByIndex.map { $0.label }
            let segments = app.buttons.matching(NSPredicate(format: "label MATCHES '(Live|Upcoming|Ended), .*'")).allElementsBoundByIndex.map { $0.label }
            Q3.note("gap \(label): notices \(notices); segments \(segments)")
            Q3.shot("gap-\(label)-inventory")
            let rows = myBidsRows(app)
            Q3.note("gap \(label): My bids rows \(rows.map { String($0.prefix(110)) })")
            Q3.shot("gap-\(label)-mybids")
            app.terminate()
        }
    }

    // MARK: Photos

    /// Cold photo cache: do the rows move when the photos arrive?
    @MainActor
    func testE12PhotosColdCache() {
        let warm = launch(Q3.args())
        warm.terminate()
        if let folder = Q3Container.supportFolder() {
            let caches = folder.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Caches")
            let before = (try? FileManager.default.contentsOfDirectory(atPath: caches.path)) ?? []
            for item in before { try? FileManager.default.removeItem(at: caches.appendingPathComponent(item)) }
            Q3.note("photos: cleared Caches (\(before))")
        }
        let app = XCUIApplication()
        app.launchArguments = Q3.args(profile: "instant")
        app.launch()
        _ = app.inventoryList.waitForExistence(timeout: 12)
        var frames: [String] = []
        for (i, t) in [0.0, 0.4, 1.0, 2.0, 4.0].enumerated() {
            RunLoop.current.run(until: Date().addingTimeInterval(i == 0 ? 0 : t - [0.0, 0.0, 0.4, 1.0, 2.0][i]))
            frames.append("t=\(t): row0 \(app.lotRow(at: 0).frame) row1 \(app.lotRow(at: 1).frame)")
            Q3.shot("photos-cold-list-\(i)")
        }
        Q3.note("photos cold list frames: \(frames)")
        app.lotRow(at: 0).tap()
        _ = app.buttons["detail.bid"].waitForExistence(timeout: 5)
        Q3.shot("photos-cold-detail-0")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        Q3.shot("photos-cold-detail-1")
        let next = app.buttons["Next photo"]
        if next.exists { next.tap(); RunLoop.current.run(until: Date().addingTimeInterval(0.15)); Q3.shot("photos-cold-detail-next-fast"); RunLoop.current.run(until: Date().addingTimeInterval(1.5)); Q3.shot("photos-cold-detail-next-settled") }
    }

    // MARK: The two debug switches together, and relaunch

    @MainActor
    func testE13SwitchesTogetherAndAfterRelaunch() {
        let app = launch(Q3.args())
        openSettings(app)
        setSwitch("settings.failNext", on: true, in: app)
        setSwitch("settings.simulateOffline", on: true, in: app)
        closeSettings(app)
        app.lotRow(at: 0).tap()
        Q3.note("both on: bid enabled \(app.buttons["detail.bid"].waitForExistence(timeout: 5) && app.buttons["detail.bid"].isEnabled)")
        app.navigationBars.buttons.firstMatch.tap()
        openSettings(app)
        setSwitch("settings.simulateOffline", on: false, in: app)
        Q3.note("offline off again: failNext still on: \(app.switches["settings.failNext"].value as? String ?? "?")")
        closeSettings(app)
        app.lotRow(at: 0).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        let failure = app.descendants(matching: .any)["bid.failure"]
        Q3.note("after offline off, first bid fails because of the armed switch: \(failure.waitForExistence(timeout: 10))")
        app.buttons["bid.cancel"].tap()
        app.terminate()

        // Relaunch: neither switch is remembered.
        let again = launch(Q3.args(resetLedger: false))
        openSettings(again)
        Q3.note("after relaunch: failNext \(again.switches["settings.failNext"].exists ? "?" : "not visible yet")")
        setSwitch("settings.simulateOffline", on: false, in: again)
        Q3.note("after relaunch: failNext value \(again.switches["settings.failNext"].value as? String ?? "?"), offline value \(again.switches["settings.simulateOffline"].value as? String ?? "?")")
        Q3.shot("switches-after-relaunch")
    }

    /// iPad: Reset demo while a lot with a winning banner is open in the detail column.
    @MainActor
    func testE14ResetWithLotOpenOnIPad() throws {
        try XCTSkipUnless(XCUIApplication.runsOnIPad, "iPad only")
        let app = launch(Q3.args())
        app.lotRow(at: 0).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        Q3.shot("ipad-reset-1-winning")
        openSettings(app)
        resetDemo(app)
        closeSettings(app)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.note("ipad reset: banner still there \(app.staticTexts["bid.banner.message"].exists); bid button \(app.buttons["detail.bid"].exists)")
        Q3.shot("ipad-reset-2-after")
    }

    /// iPad or phone: offline banner and failed-bid text in the layout this device uses.
    @MainActor
    func testE15OfflineSpotCheck() {
        let app = launch(Q3.args())
        openSettings(app)
        setSwitch("settings.simulateOffline", on: true, in: app)
        closeSettings(app)
        Q3.note("offline spot check: banner \(app.offlineBanner.waitForExistence(timeout: 3))")
        Q3.shot("spot-offline-inventory")
        app.lotRow(at: 1).tap()
        Q3.note("offline spot check: reason \(app.staticTexts["detail.bar.reason"].waitForExistence(timeout: 5) ? app.staticTexts["detail.bar.reason"].label : "none"); bid enabled \(app.buttons["detail.bid"].isEnabled)")
        Q3.shot("spot-offline-detail")
        if !XCUIApplication.runsOnIPad { app.navigationBars.buttons.firstMatch.tap() }
        openSettings(app)
        setSwitch("settings.simulateOffline", on: false, in: app)
        setSwitch("settings.failNext", on: true, in: app)
        closeSettings(app)
        Q3.note("online again: banner gone \(self.eventually(5) { !app.offlineBanner.exists })")
        app.lotRow(at: 1).tap()
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        let failure = app.descendants(matching: .any)["bid.failure"]
        Q3.note("spot failNext: failure shown \(failure.waitForExistence(timeout: 10)) \(failure.exists ? failure.label : "")")
        Q3.shot("spot-failnext")
        app.buttons["bid.confirm"].tap()
        Q3.note("spot try again: banner \(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))")
        Q3.shot("spot-after-retry")
    }

    /// Unreliable network: pull to refresh until one fails, and look at the notice.
    @MainActor
    func testE16PullToRefreshFailsOnUnreliable() {
        let app = XCUIApplication()
        app.launchArguments = Q3.args(profile: "unreliable")
        app.launch()
        var tries = 0
        while !app.inventoryList.waitForExistence(timeout: 6) && tries < 8 {
            if app.buttons["inventory.retry"].exists { app.buttons["inventory.retry"].tap() }
            tries += 1
        }
        XCTAssertTrue(app.inventoryList.exists)
        let notice = app.staticTexts["Couldn't refresh. Showing the last loaded auctions."]
        var pulls = 0
        while !notice.exists && pulls < 12 {
            let list = app.inventoryList
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
            RunLoop.current.run(until: Date().addingTimeInterval(3.2))
            pulls += 1
        }
        Q3.note("unreliable pull to refresh: notice after \(pulls) pull(s): \(notice.exists)")
        Q3.shot("unreliable-refresh-notice")
        if notice.exists {
            // Does it clear itself, and does the close button work?
            RunLoop.current.run(until: Date().addingTimeInterval(8))
            Q3.note("unreliable pull to refresh: notice still up after 8 s: \(notice.exists)")
        }
    }

    // MARK: Winning when the lot ends

    /// Bid on B-0040 with nobody answering and stay on the lot until it ends.
    @MainActor
    func testE17WinningLotEnds() {
        let app = launch(Q3.args(fixedNow: nil))
        let began = Date()
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        XCTAssertTrue(app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10))
        Q3.shot("win-1-after-bid")
        while Date().timeIntervalSince(began) < 172 { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        Q3.shot("win-2-before-end")
        var endedAt: Double?
        let won = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'you won' OR label CONTAINS[c] 'won this'"))
        while Date().timeIntervalSince(began) < 200 {
            if won.count > 0 { endedAt = Date().timeIntervalSince(began); break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        Q3.note("win: 'won' text appeared at +\(endedAt.map { String(format: "%.1f", $0) } ?? "never") s: \(won.allElementsBoundByIndex.map { $0.label })")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        Q3.shot("win-3-after-end")
        Q3.note("win: success banner still shown: \(app.staticTexts["bid.banner.message"].exists ? app.staticTexts["bid.banner.message"].label : "gone"); bid button \(app.buttons["detail.bid"].exists); all static texts with 'win': \(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'win'")).allElementsBoundByIndex.map { $0.label })")
        app.navigationBars.buttons.firstMatch.tap()
        if app.buttons["Clear text"].exists { app.buttons["Clear text"].tap() }
        Q3.shot("win-4-inventory")
        let rows = myBidsRows(app)
        Q3.note("win: My bids rows \(rows.map { String($0.prefix(80)) })")
        Q3.shot("win-5-mybids")
    }

    /// The network setting chosen in Settings is remembered. Does a later launch keep it?
    @MainActor
    func testE18ProfileChoiceIsRemembered() {
        var args = ["-skipOnboarding", "-rival", "off", "-browsingView", "compact", "-hasSeenWelcome", "YES", "-fixedNow", Q3.fixedNow, "-resetLedger", "-resetSettings", "-networkProfile", "fast"]
        let app = launch(args)
        openSettings(app)
        let unreliable = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Unreliable'")).firstMatch
        Q3.note("profile: Unreliable option found \(unreliable.waitForExistence(timeout: 3))")
        unreliable.tap()
        Q3.shot("profile-picked-unreliable")
        closeSettings(app)
        app.terminate()
        // Relaunch with no profile argument and no reset.
        args = ["-skipOnboarding", "-rival", "off", "-browsingView", "compact", "-hasSeenWelcome", "YES", "-fixedNow", Q3.fixedNow, "-resetLedger"]
        let again = XCUIApplication()
        again.launchArguments = args
        again.launch()
        var attempts = 0
        while !again.inventoryList.waitForExistence(timeout: 5) && attempts < 8 {
            if again.buttons["inventory.retry"].exists { Q3.note("profile after relaunch: first load failed, Retry shown"); Q3.shot("profile-after-relaunch-load-failed"); again.buttons["inventory.retry"].tap() }
            attempts += 1
        }
        XCTAssertTrue(again.inventoryList.exists)
        openSettings(again)
        let selected = again.buttons.matching(NSPredicate(format: "label CONTAINS 'Unreliable'")).firstMatch
        Q3.note("profile after relaunch: Unreliable option isSelected \(selected.isSelected), value \(String(describing: selected.value))")
        Q3.shot("profile-after-relaunch")
        // Put things back.
        again.terminate()
        let clean = XCUIApplication()
        clean.launchArguments = ["-resetSettings", "-resetLedger", "-skipOnboarding", "-fixedNow", Q3.fixedNow]
        clean.launch()
        _ = clean.inventoryList.waitForExistence(timeout: 10)
        clean.terminate()
    }
}
