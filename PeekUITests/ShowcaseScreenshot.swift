import XCTest

/// Takes the README screenshot: the real switcher over made-up windows and wallpaper.
/// Skipped unless asked for:
///   TEST_RUNNER_PEEK_SHOWCASE=1 xcodebuild test … -only-testing:PeekUITests/ShowcaseScreenshot
/// then copy the file it prints ("Wrote …") to docs/switcher.png.
final class ShowcaseScreenshot: XCTestCase {
    @MainActor
    func testSwitcherScreenshot() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PEEK_SHOWCASE"] != nil, "README screenshot only")

        let app = XCUIApplication()
        app.launchArguments = [
            "-PeekFakePermissions", "accessibility,screenRecording",
            "-PeekFakeWindowList", "YES",
            "-PeekShowcase", "YES",
        ]
        app.launch()
        XCTAssertTrue(app.statusItems.firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)

        let panel = app.descendants(matching: .any)["switcher"]
        var shot: XCUIScreenshot?
        var frame = CGRect.zero
        XCUIElement.perform(withKeyModifiers: .option) {
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            XCTAssertTrue(panel.waitForExistence(timeout: 2))
            app.typeKey(XCUIKeyboardKey.tab, modifierFlags: .option)
            Thread.sleep(forTimeInterval: 1)
            frame = panel.frame
            shot = XCUIScreen.main.screenshot()
        }
        let screenshot = try XCTUnwrap(shot)

        let full = try XCTUnwrap(screenshot.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        // The panel's frame is in points; the screenshot is in pixels.
        let scale = CGFloat(full.width) / (NSScreen.main?.frame.width ?? CGFloat(full.width))
        let margin = CGSize(width: 90, height: 80)
        let crop = frame.insetBy(dx: -margin.width, dy: -margin.height)
        let pixels = CGRect(x: crop.minX * scale, y: crop.minY * scale, width: crop.width * scale, height: crop.height * scale)
        let image = try XCTUnwrap(full.cropping(to: pixels.integral))

        // The test runner can't write into the project; copy it from here into docs/switcher.png.
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("peek-switcher.png")
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: out)
        print("Wrote \(out.path)")
    }
}
