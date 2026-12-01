import XCTest

/// Drives the real keyboard tap: holds Option and taps Tab, as a person would.
final class SwitcherUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(extraWindows: Int = 0) {
        app = XCUIApplication()
        app.launchArguments = [
            "-PeekFakePermissions", "accessibility,screenRecording",
            "-PeekFakeWindowList", "YES",
            "-PeekFakeExtraWindows", "\(extraWindows)",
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
        [101, 102, 103, 104].filter {
            let item = app.descendants(matching: .any)["switcher.item.\($0)"]
            return item.exists && item.isSelected
        }
    }

    @MainActor
    private func item(_ id: Int) -> XCUIElement {
        app.descendants(matching: .any)["switcher.item.\(id)"]
    }

    @MainActor
    private func tab(_ name: String) -> XCUIElement {
        app.descendants(matching: .any)["switcher.tab.\(name)"]
    }

    // The fake list: 101 on Desktop 1 (current), 102 on Desktop 2, 103 minimized, 104 full screen.
    // This Desktop shows 101 and 103.

    @MainActor
    func testHoldingOptionAndTappingTabShowsWindowsAndMovesTheHighlight() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertTrue(tab("thisDesktop").isSelected)
            XCTAssertTrue(item(101).exists)
            XCTAssertTrue(item(103).exists)
            XCTAssertFalse(item(102).exists, "102 is on another desktop")
            XCTAssertFalse(item(104).exists, "104 is on another desktop")
            XCTAssertEqual(selected(), [103])

            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertEqual(selected(), [101])

            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option, .shift])
            XCTAssertEqual(selected(), [103])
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
            XCTAssertEqual(selected(), [103])
        }
    }

    @MainActor
    func testTooManyWindowsScrollAndTheHighlightStaysInView() {
        launch(extraWindows: 40)

        XCUIElement.perform(withKeyModifiers: [.option, .shift]) {
            // Backwards starts on the last window, at the bottom of the list.
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option, .shift])
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertTrue(app.descendants(matching: .any)["switcher.scroll"].exists)
            let display = XCUIScreen.main.screenshot().image.size
            XCTAssertLessThanOrEqual(panel.frame.height, display.height, "fits on the screen")
            let highlighted = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'switcher.item.' AND selected == true")).firstMatch
            XCTAssertTrue(highlighted.waitForExistence(timeout: 2))
            XCTAssertTrue(highlighted.isHittable, "scrolled into view")
            let last = highlighted.identifier

            // Option+Tab from the last window wraps to the first, at the top.
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option])
            let wrapped = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'switcher.item.' AND selected == true")).firstMatch
            XCTAssertTrue(wrapped.waitForExistence(timeout: 2))
            XCTAssertNotEqual(wrapped.identifier, last)
            XCTAssertTrue(wrapped.isHittable, "scrolled back to the top")
        }
    }

    @MainActor
    func testAFewWindowsDontScroll() {
        launch()

        XCUIElement.perform(withKeyModifiers: [.option]) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: [.option])
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertFalse(app.descendants(matching: .any)["switcher.scroll"].exists)
        }
    }

    @MainActor
    func testGraveFlipsBetweenThisDesktopAndAllDesktops() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))

            app.typeKey("`", modifierFlags: .option)
            XCTAssertTrue(tab("allDesktops").isSelected)
            for id in [101, 102, 103, 104] {
                XCTAssertTrue(item(id).exists, "missing \(id)")
            }
            XCTAssertEqual(selected(), [103], "the highlighted window stays highlighted")

            app.typeKey("`", modifierFlags: .option)
            XCTAssertTrue(tab("thisDesktop").isSelected)
            XCTAssertFalse(item(102).exists)
        }

        XCTAssertTrue(panel.waitForNonExistence(timeout: 2))
    }

    @MainActor
    func testClickingATabSwitchesToIt() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertTrue(tab("allDesktops").waitForExistence(timeout: 2))
            tab("allDesktops").click()
            XCTAssertTrue(item(102).waitForExistence(timeout: 2))
            XCTAssertTrue(tab("allDesktops").isSelected)
            XCTAssertTrue(panel.exists, "clicking a tab keeps the switcher open")
        }
    }

    @MainActor
    func testEveryOpenStartsOnThisDesktop() {
        launch()

        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            app.typeKey("`", modifierFlags: .option)
            XCTAssertTrue(tab("allDesktops").isSelected)
            app.typeKey(XCUIKeyboardKey.escape, modifierFlags: .option)
            XCTAssertTrue(panel.waitForNonExistence(timeout: 2))
        }
        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            XCTAssertTrue(tab("thisDesktop").isSelected)
            app.typeKey(XCUIKeyboardKey.escape, modifierFlags: .option)
        }
    }
}
