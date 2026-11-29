import XCTest

final class PeekUITests: XCTestCase {
    @MainActor
    func testAppLaunchesAndShowsItsWindow() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Peek"].waitForExistence(timeout: 5))
    }
}
