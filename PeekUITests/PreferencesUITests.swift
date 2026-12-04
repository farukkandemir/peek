import XCTest

final class PreferencesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Always passes a fake login item, so tests never change the real Login Items.
    private func launch(granted: String, loginItem: String = "off", loginItemFails: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PeekFakePermissions", granted, "-PeekFakeLoginItem", loginItem]
        if loginItemFails { app.launchArguments += ["-PeekFakeLoginItemFails", "YES"] }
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

        XCTAssertTrue(app.windows["peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(status(app, "accessibility").value as? String, "Not granted")
        XCTAssertEqual(status(app, "screenRecording").value as? String, "Not granted")
        XCTAssertTrue(grantButton(app, "accessibility").exists)
        XCTAssertTrue(grantButton(app, "screenRecording").exists)
    }

    @MainActor
    func testEachPermissionShowsItsOwnStatus() {
        let app = launch(granted: "accessibility")

        XCTAssertTrue(app.windows["peek Preferences"].waitForExistence(timeout: 5))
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
        XCTAssertFalse(app.windows["peek Preferences"].waitForExistence(timeout: 2))

        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        statusItem.click()
        statusItem.menuItems["Preferences…"].click()

        XCTAssertTrue(app.windows["peek Preferences"].waitForExistence(timeout: 5))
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

        XCTAssertTrue(app.windows["peek Preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.matching(identifier: "peek Preferences").count, 1)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testMenuQuitsPeek() {
        let app = launch(granted: "accessibility,screenRecording")
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))

        statusItem.click()
        statusItem.menuItems["Quit peek"].click()

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private func launchAtLoginSwitch(_ app: XCUIApplication) -> XCUIElement {
        app.windows["peek Preferences"].switches["launchAtLogin"]
    }

    @MainActor
    func testLaunchAtLoginStartsOffAndTurnsOnAndOff() {
        let app = launch(granted: "none")
        let toggle = launchAtLoginSwitch(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? Int, 0)

        toggle.click()
        XCTAssertEqual(toggle.value as? Int, 1)

        toggle.click()
        XCTAssertEqual(toggle.value as? Int, 0)
        XCTAssertFalse(app.buttons["launchAtLogin.openSettings"].exists)
    }

    @MainActor
    func testLaunchAtLoginWaitingForApprovalOffersSystemSettings() {
        let app = launch(granted: "none", loginItem: "needsApproval")
        let toggle = launchAtLoginSwitch(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? Int, 1)
        let openSettings = app.buttons["launchAtLogin.openSettings"]
        XCTAssertTrue(openSettings.exists)
        openSettings.click()

        toggle.click()
        XCTAssertEqual(toggle.value as? Int, 0)
        XCTAssertFalse(openSettings.exists)
    }

    @MainActor
    func testARefusedChangeSnapsBackAndSaysWhy() {
        let app = launch(granted: "none", loginItemFails: true)
        let toggle = launchAtLoginSwitch(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))

        for _ in 0..<2 {
            toggle.click()
            XCTAssertTrue(app.staticTexts["launchAtLogin.failure"].waitForExistence(timeout: 2))
            XCTAssertEqual(toggle.value as? Int, 0)
        }
    }
}
