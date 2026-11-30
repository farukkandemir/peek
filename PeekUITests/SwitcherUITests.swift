import XCTest

/// Drives the real keyboard tap: holds Option and taps Tab, as a person would.
final class SwitcherUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchArguments = [
            "-PeekFakePermissions", "accessibility,screenRecording",
            "-PeekFakeWindowList", "YES",
        ]
        app.launch()
        XCTAssertTrue(app.statusItems.firstMatch.waitForExistence(timeout: 5))
        // Give the keyboard tap a moment to start.
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private var panel: XCUIElement {
        app.descendants(matching: .any)["switcher"]
    }

    @MainActor
    private func selected() -> [Int] {
        [101, 102, 103, 104].filter { app.descendants(matching: .any)["switcher.item.\($0)"].isSelected }
    }

    @MainActor
    func testHoldingOptionAndTappingTabShowsWindowsAndMovesTheHighlight() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            for id in [101, 102, 103, 104] {
                XCTAssertTrue(app.descendants(matching: .any)["switcher.item.\(id)"].exists, "missing \(id)")
            }
            XCTAssertEqual(selected(), [102])

            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertEqual(selected(), [103])

            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option, .shift])
            XCTAssertEqual(selected(), [102])
        }

        XCTAssertTrue(panel.waitForNonExistence(timeout: 2), "releasing Option should close the switcher")
    }

    @MainActor
    func testEscapeClosesTheSwitcher() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            app.typeKey(XCUIKeyboardKey.escape, modifierFlags: .option)
            XCTAssertTrue(panel.waitForNonExistence(timeout: 2))
        }
    }

    @MainActor
    func testShiftTabOpensOnTheLastWindow() {
        launch()

        XCUIElement.perform(withKeyModifiers: [.option, .shift]) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option, .shift])
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertEqual(selected(), [104])
        }
    }
}
