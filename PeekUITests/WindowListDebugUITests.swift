import XCTest

final class WindowListDebugUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openWindowList() {
        app = XCUIApplication()
        app.launchArguments = [
            "-PeekFakePermissions", "accessibility,screenRecording",
            "-PeekFakeWindowList", "YES",
        ]
        app.launch()
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        statusItem.click()
        statusItem.menuItems["Window List (Debug)"].click()
        XCTAssertTrue(app.windows["Window List (Debug)"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func text(_ identifier: String) -> String? {
        let element = app.staticTexts[identifier]
        XCTAssertTrue(element.waitForExistence(timeout: 2), "missing \(identifier)")
        return element.value as? String
    }

    @MainActor
    func testListsWindowsWithTheirDesktop() {
        openWindowList()

        XCTAssertEqual(text("windowList.summary"), "Current: Desktop 1 · 4 windows · 1 filtered out")
        XCTAssertEqual(text("window.101.title"), "Apple")
        XCTAssertEqual(text("window.101.desktop"), "Desktop 1")
        XCTAssertEqual(text("window.102.desktop"), "Desktop 2")
        XCTAssertEqual(text("window.103.desktop"), "Minimized")
        XCTAssertEqual(text("window.104.desktop"), "Full Screen")
        XCTAssertFalse(app.staticTexts["window.201.title"].exists)
    }

    @MainActor
    func testShowsWhyWindowsWereFilteredOut() {
        openWindowList()

        app.checkBoxes["windowList.showExcluded"].click()

        XCTAssertEqual(text("excluded.201.reason"), "app has no Dock icon")
        XCTAssertFalse(app.staticTexts["window.101.title"].exists)
    }
}

extension WindowListDebugUITests {
    @MainActor
    func testShowsAThumbnailForEachCapturedWindow() {
        openWindowList()

        for id in [101, 102, 104] {
            XCTAssertTrue(app.descendants(matching: .any)["window.\(id).thumbnail"].waitForExistence(timeout: 3), "no thumbnail for \(id)")
        }
        XCTAssertTrue(app.descendants(matching: .any)["window.103.noThumbnail"].exists)
        XCTAssertEqual(text("windowList.thumbnailSummary")?.hasPrefix("Thumbnails: 3 of 4 · last refresh"), true)
    }
}
