#if os(iOS)
import XCTest

/// Screenshots for the README's design system section. They only look and save PNGs; they fail only
/// when a step can't run. Skipped unless `DS_SHOTS_DIR` is set (pass it as `TEST_RUNNER_DS_SHOTS_DIR`),
/// so they never run in CI. `DS_TAG` sets the file name prefix. Dark mode and text size come from the
/// simulator (`simctl ui`), not from the test.
@MainActor
final class DesignSystemShotsUITests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private var dir: URL? { env["DS_SHOTS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) } }
    private var tag: String { env["DS_TAG"] ?? "dev" }

    override func setUp() async throws {
        try XCTSkipUnless(env["DS_SHOTS_DIR"] != nil, "Set DS_SHOTS_DIR to capture the README shots")
        continueAfterFailure = true
    }

    /// The list, a lot, and the bid sheet, with photos loaded.
    func testLook() {
        let app = start(args())
        pause(3); shot("list")
        app.lotRow(at: 0).tap()
        pause(2); shot("detail")
        app.buttons["detail.bid"].tap()
        _ = app.buttons["bid.confirm"].waitForExistence(timeout: 5)
        pause(0.8); shot("sheet")
    }

    /// The loading skeleton on a slower network, then a lot whose photos all fail.
    func testSkeletonAndPhotoUnavailable() {
        let app = XCUIApplication()
        app.launchArguments = ["-skipOnboarding", "-networkProfile", "realistic", "-rival", "off", "-browsingView", "comfortable", "-resetLedger"]
        app.launch()
        pause(0.7); shot("skeleton")
        app.terminate()
        let failing = start(args() + ["-failPhotos"])
        failing.lotRow(at: 0).tap()
        _ = failing.buttons["photo.retry"].waitForExistence(timeout: 10)
        pause(0.5); shot("photo-unavailable")
    }

    /// Bid on B-0040 with the rival off, wait for the auction to end (about 3 minutes after the
    /// reset), and show it as won in My bids.
    func testWonInMyBids() {
        let app = start(args(rows: "compact"))
        let began = Date()
        openLot("B-0040", in: app)
        app.buttons["detail.bid"].tap()
        app.buttons["bid.confirm"].tap()
        _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        pause(1); shot("winning")
        let won = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'you won' OR label CONTAINS[c] 'won this'"))
        while Date().timeIntervalSince(began) < 230, won.count == 0 { pause(1) }
        pause(1); shot("won-detail")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["My bids"].firstMatch.tap()
        pause(1.5); shot("won-mybids")
    }

    /// The README demo: browse, search B-0040, bid, the rival outbids, then My bids. Fast network,
    /// rival on, a fresh ledger. Record it with `simctl io recordVideo` while it runs; `<tag>-mark-start.txt`
    /// marks when the app is up, so the video can be trimmed.
    func testDemo() {
        let app = start(args(rival: "on"))
        mark("start")
        pause(2.5)
        app.swipeUp(velocity: .slow); pause(1.5)
        app.swipeDown(velocity: .slow); pause(1.5)
        let field = app.searchFields.firstMatch
        if !field.exists { app.inventoryList.swipeDown() }
        _ = field.waitForExistence(timeout: 5)
        field.tap(); pause(0.6)
        field.typeText("B-0040"); pause(1.8)
        app.lotRow(at: 0).tap(); pause(2.5)
        app.buttons["detail.bid"].tap()
        _ = app.buttons["bid.confirm"].waitForExistence(timeout: 5)
        pause(2)
        app.buttons["bid.confirm"].tap()
        _ = app.staticTexts["bid.banner.message"].waitForExistence(timeout: 10)
        pause(1.5)
        _ = app.descendants(matching: .any)["outbid.banner"].waitForExistence(timeout: 30)
        pause(4)
        app.navigationBars.buttons.firstMatch.tap(); pause(1)
        app.buttons["My bids"].firstMatch.tap(); pause(4)
        mark("end")
    }

    private func args(rows: String = "comfortable", rival: String = "off") -> [String] {
        ["-skipOnboarding", "-networkProfile", "fast", "-rival", rival, "-browsingView", rows, "-resetLedger"]
    }

    private func mark(_ label: String) {
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? "\(Date().timeIntervalSince1970)".write(to: dir.appendingPathComponent("\(tag)-mark-\(label).txt"), atomically: true, encoding: .utf8)
    }

    private func start(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        _ = app.inventoryList.waitForExistence(timeout: 20)
        return app
    }

    private func pause(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent("\(tag)-\(name).png"))
    }
}

#endif
