#if os(iOS)
import XCTest

/// Drives the README demo while `simctl io recordVideo` records the simulator. Skipped unless
/// `DEMO_DIR` is set (pass it as `TEST_RUNNER_DEMO_DIR`), so it never runs in CI. It writes
/// `mark-start.txt` just before the launch and `mark-end.txt` at the end, as Unix times, so the
/// video can be trimmed to the app.
///
/// The story: photos load on a cold launch, the LIVE badge, A-0003 opens, a $10,400 bid wins, the
/// rival answers $10,500 (meeting the reserve, so the lock opens), then My bids.
@MainActor
final class DemoRecordingUITests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var dir: URL? { env["DEMO_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) } }

    override func setUp() async throws {
        try XCTSkipUnless(env["DEMO_DIR"] != nil, "Set DEMO_DIR to drive the README demo recording")
        continueAfterFailure = true
    }

    func testDemo() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skipOnboarding", "-resetLedger", "-networkProfile", "fast", "-rival", "on",
            "-browsingView", "compact", "-photoDelayMs", env["DEMO_PHOTO_DELAY_MS"] ?? "2300",
        ]
        mark("start")
        app.launch()
        XCTAssertTrue(app.inventoryList.waitForExistence(timeout: 20))

        // 1 and 2: the chips breathe, the photos fade in, the LIVE badge's waves fill in.
        pause(5)

        // 3: open A-0003.
        let row = app.lotRow(lot: "A-0003")
        if !(row.exists && row.isHittable) {
            let field = app.searchFields.firstMatch
            if !field.exists { app.inventoryList.swipeDown() }
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap(); pause(0.5)
            field.typeText("A-0003"); pause(1.5)
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["detail.bid"].waitForExistence(timeout: 10))
        pause(2.5)

        // 4: three +$100 steps from the $10,100 minimum is $10,400, under the $10,500 reserve.
        app.buttons["detail.bid"].tap()
        let confirm = app.buttons["bid.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        pause(1.5)
        for _ in 0..<3 {
            app.buttons["bid.chip.100"].tap()
            pause(0.6)
        }
        pause(1)
        confirm.tap()

        // 5: stay on the lot. The rival answers 4 to 10 s after the bid; the lock opens 1.5 s later.
        let banner = app.descendants(matching: .any)["outbid.banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "The rival should answer")
        pause(5)

        // 6: My bids, through the tab bar that stays on the lot screen.
        let tab = app.tabBars.buttons["My bids"]
        if tab.exists { tab.tap() } else { app.buttons["My bids"].firstMatch.tap() }
        pause(4.5)
        mark("end")
    }

    private func mark(_ label: String) {
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? "\(Date().timeIntervalSince1970)".write(to: dir.appendingPathComponent("mark-\(label).txt"), atomically: true, encoding: .utf8)
    }

    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
}

#endif
