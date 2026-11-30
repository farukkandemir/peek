import XCTest

final class PreferencesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(granted: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PeekFakePermissions", granted]
        app.launch()
        return app
    }

    private func status(_ app: XCUIApplication, _ permission: String) -> XCUIElement {
        app.staticTexts["permission.\(permission).status"]
    }

    private func grantButton(_ app: XCUIApplication, _ permission: String) -> XCUIElement {
        app.buttons["permission.\(permission).grant"]
    }

    @MainActor
    func testPreferencesOpenAtLaunchWhenPermissionsAreMissing() {
        let app = launch(granted: "none")

        XCTAssertTrue(app.windows["Peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(status(app, "accessibility").value as? String, "Not granted")
        XCTAssertEqual(status(app, "screenRecording").value as? String, "Not granted")
        XCTAssertTrue(grantButton(app, "accessibility").exists)
        XCTAssertTrue(grantButton(app, "screenRecording").exists)
    }

    @MainActor
    func testEachPermissionShowsItsOwnStatus() {
        let app = launch(granted: "accessibility")

        XCTAssertTrue(app.windows["Peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(status(app, "accessibility").value as? String, "Granted")
        XCTAssertFalse(grantButton(app, "accessibility").exists)
        XCTAssertEqual(status(app, "screenRecording").value as? String, "Not granted")
        XCTAssertTrue(grantButton(app, "screenRecording").exists)
    }

    @MainActor
    func testGrantButtonUpdatesStatus() {
        let app = launch(granted: "accessibility")
        let button = grantButton(app, "screenRecording")
        XCTAssertTrue(button.waitForExistence(timeout: 5))

        button.click()

        XCTAssertEqual(status(app, "screenRecording").value as? String, "Granted")
        XCTAssertFalse(button.exists)
    }

    @MainActor
    func testNoWindowAtLaunchWhenAllGrantedAndMenuOpensPreferences() {
        let app = launch(granted: "accessibility,screenRecording")
        XCTAssertFalse(app.windows["Peek Preferences"].waitForExistence(timeout: 2))

        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        statusItem.click()
        statusItem.menuItems["Preferences…"].click()

        XCTAssertTrue(app.windows["Peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(status(app, "accessibility").value as? String, "Granted")
        XCTAssertEqual(status(app, "screenRecording").value as? String, "Granted")
    }

    @MainActor
    func testPreferencesReusesOneWindowAndComesToFront() {
        let app = launch(granted: "accessibility,screenRecording")
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))

        for _ in 0..<2 {
            statusItem.click()
            statusItem.menuItems["Preferences…"].click()
        }

        XCTAssertTrue(app.windows["Peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.matching(identifier: "Peek Preferences").count, 1)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testMenuQuitsPeek() {
        let app = launch(granted: "accessibility,screenRecording")
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))

        statusItem.click()
        statusItem.menuItems["Quit Peek"].click()

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }
}
