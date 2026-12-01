import XCTest

/// Shows the Dock preview with a pretend hover (no real Dock): the fake window list has one window
/// per app, with pid = window id.
final class DockPreviewUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(hoveringPID pid: Int) {
        app = XCUIApplication()
        app.launchArguments = [
            "-PeekFakePermissions", "accessibility,screenRecording",
            "-PeekFakeWindowList", "YES",
            "-PeekFakeDockHover", "\(pid)",
        ]
        app.launch()
        XCTAssertTrue(app.statusItems.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private var preview: XCUIElement {
        app.descendants(matching: .any)["dockPreview"]
    }

    @MainActor
    func testRestingOnAnAppShowsItsWindows() {
        launch(hoveringPID: 101)
        XCTAssertTrue(preview.waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["dockPreview.item.101"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["dockPreview.item.102"].exists, "only that app's windows")
    }

    @MainActor
    func testClickingAWindowClosesThePreview() {
        launch(hoveringPID: 101)
        let item = app.descendants(matching: .any)["dockPreview.item.101"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        item.click()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testAnAppWithNoWindowsShowsNoPreview() {
        launch(hoveringPID: 999)
        XCTAssertFalse(preview.waitForExistence(timeout: 2))
    }
}
