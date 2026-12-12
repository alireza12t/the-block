import XCTest

final class TheBlockUITests: XCTestCase {
    @MainActor
    func testLaunchShowsVehicleCount() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["200 vehicles"].waitForExistence(timeout: 10))
    }
}
