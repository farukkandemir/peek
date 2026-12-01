import AppKit
import Testing
@testable import Peek

@MainActor
struct DockPreviewPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1500, height: 1000)
    private let size = CGSize(width: 400, height: 150)

    @Test func turnsAccessibilityFramesIntoAppKitFrames() {
        let ax = CGRect(x: 100, y: 940, width: 40, height: 50)
        #expect(DockPreviewPlacement.appKitFrame(fromAccessibility: ax, mainScreenHeight: 1000)
            == CGRect(x: 100, y: 10, width: 40, height: 50))
    }

    @Test func aBottomDockPutsThePreviewCenteredAboveTheIcon() {
        let icon = CGRect(x: 730, y: 5, width: 40, height: 50)
        #expect(DockPreviewPlacement.edge(of: icon, on: screen) == .bottom)
        #expect(DockPreviewPlacement.origin(for: size, icon: icon, screen: screen)
            == CGPoint(x: 550, y: 55 + DockPreviewPlacement.gap))
    }

    @Test func staysInsideTheScreenNearItsEdge() {
        let icon = CGRect(x: 20, y: 5, width: 40, height: 50)
        let origin = DockPreviewPlacement.origin(for: size, icon: icon, screen: screen)
        #expect(origin.x == DockPreviewPlacement.screenMargin)
        let farRight = CGRect(x: 1440, y: 5, width: 40, height: 50)
        #expect(DockPreviewPlacement.origin(for: size, icon: farRight, screen: screen).x
            == 1500 - DockPreviewPlacement.screenMargin - 400)
    }

    @Test func sideDocksPutThePreviewBesideTheIcon() {
        let left = CGRect(x: 5, y: 500, width: 50, height: 40)
        #expect(DockPreviewPlacement.edge(of: left, on: screen) == .left)
        #expect(DockPreviewPlacement.origin(for: size, icon: left, screen: screen).x == 55 + DockPreviewPlacement.gap)

        let right = CGRect(x: 1445, y: 500, width: 50, height: 40)
        #expect(DockPreviewPlacement.edge(of: right, on: screen) == .right)
        #expect(DockPreviewPlacement.origin(for: size, icon: right, screen: screen).x
            == 1445 - DockPreviewPlacement.gap - 400)
    }

    @Test func staysInsideTheScreenVertically() {
        let left = CGRect(x: 0, y: 40, width: 50, height: 40)
        #expect(DockPreviewPlacement.origin(for: size, icon: left, screen: screen).y == DockPreviewPlacement.screenMargin)
        let tall = CGSize(width: 400, height: 2000)
        let bottom = CGRect(x: 730, y: 5, width: 40, height: 50)
        #expect(DockPreviewPlacement.origin(for: tall, icon: bottom, screen: screen).y == DockPreviewPlacement.screenMargin)
    }

    @Test func anAutoHidingBottomDockIsPlacedWhereItWillSettle() {
        // Mid-slide, the Dock reports its icons partly below the screen.
        let dock = CGRect(x: 450, y: -30, width: 600, height: 57)
        let icon = CGRect(x: 730, y: -27, width: 45, height: 57)
        #expect(DockPreviewPlacement.settledIcon(icon, dock: dock, on: screen) == CGRect(x: 730, y: 0, width: 45, height: 57))
    }

    @Test func autoHidingSideDocksAreBesideTheirEdge() {
        let left = CGRect(x: -40, y: 300, width: 57, height: 400)
        #expect(DockPreviewPlacement.settledIcon(CGRect(x: -40, y: 500, width: 57, height: 45), dock: left, on: screen)
            == CGRect(x: 0, y: 500, width: 57, height: 45))
        let right = CGRect(x: 1480, y: 300, width: 57, height: 400)
        #expect(DockPreviewPlacement.settledIcon(CGRect(x: 1480, y: 500, width: 57, height: 45), dock: right, on: screen)
            == CGRect(x: 1443, y: 500, width: 57, height: 45))
    }

    @Test func theEndIconOfAScreenWideBottomDockStillGetsThePreviewAbove() {
        let dock = CGRect(x: 0, y: 0, width: 1500, height: 80)
        let finder = CGRect(x: 10, y: 0, width: 50, height: 80)
        #expect(DockPreviewPlacement.edge(of: finder, on: screen) == .left, "the icon alone is misleading")
        #expect(DockPreviewPlacement.edge(ofDock: dock, on: screen) == .bottom)
        #expect(DockPreviewPlacement.origin(for: size, icon: finder, screen: screen, edge: .bottom).y == 80 + DockPreviewPlacement.gap)
    }

    @Test func aMagnifiedIconTallerThanTheDockKeepsThePreviewAboveIt() {
        let dock = CGRect(x: 450, y: 0, width: 600, height: 57)
        let magnified = CGRect(x: 730, y: 0, width: 90, height: 100)
        #expect(DockPreviewPlacement.settledIcon(magnified, dock: dock, on: screen).height == 100)
    }

    @Test func theGapBetweenIconAndPreviewKeepsItOpen() {
        let icon = CGRect(x: 730, y: 5, width: 40, height: 50)
        let panel = CGRect(origin: DockPreviewPlacement.origin(for: size, icon: icon, screen: screen), size: size)
        let zone = DockPreviewPlacement.hoverZone(panel: panel, icon: icon)
        #expect(zone.contains(CGPoint(x: 750, y: 58)), "the gap")
        #expect(zone.contains(CGPoint(x: 750, y: 30)), "the icon")
        #expect(zone.contains(CGPoint(x: 600, y: 150)), "the preview")
        #expect(!zone.contains(CGPoint(x: 750, y: 600)))
    }
}

struct DockRevealTargetTests {
    /// Accessibility coordinates: origin top-left, y grows downward.
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func aBottomDockIsKeptUpAtTheBottomEdgeInLineWithTheMouse() {
        let hidden = CGRect(x: 450, y: 982, width: 612, height: 57)
        let target = DockRevealTarget(dock: hidden, screen: screen)
        #expect(target.point(alignedTo: CGPoint(x: 700, y: 400)) == CGPoint(x: 700, y: 981))
        #expect(target.region == CGRect(x: 450, y: 925, width: 612, height: 57))
        #expect(target.region.contains(CGPoint(x: 700, y: 950)))
        #expect(!target.region.contains(CGPoint(x: 700, y: 900)), "the preview above the Dock")
    }

    @Test func stayAwayFromTheScreenCorners() {
        let target = DockRevealTarget(dock: CGRect(x: 450, y: 925, width: 612, height: 57), screen: screen)
        #expect(target.point(alignedTo: CGPoint(x: 0, y: 0)).x == DockRevealTarget.cornerMargin)
        #expect(target.point(alignedTo: CGPoint(x: 5000, y: 0)).x == 1512 - DockRevealTarget.cornerMargin)
    }

    @Test func sideDocksAreKeptUpAtTheirEdge() {
        let left = DockRevealTarget(dock: CGRect(x: -57, y: 300, width: 57, height: 400), screen: screen)
        #expect(left.point(alignedTo: CGPoint(x: 300, y: 500)) == CGPoint(x: 0, y: 500))
        #expect(left.region == CGRect(x: 0, y: 300, width: 57, height: 400))
        let right = DockRevealTarget(dock: CGRect(x: 1512, y: 300, width: 57, height: 400), screen: screen)
        #expect(right.point(alignedTo: CGPoint(x: 300, y: 500)) == CGPoint(x: 1511, y: 500))
        #expect(right.region == CGRect(x: 1455, y: 300, width: 57, height: 400))
    }
}

/// The fake window list: one window per app, pid = window id (101 Safari, 102 Notes, 103 TextEdit, 104 Keynote).
@MainActor
struct DockPreviewControllerTests {
    private final class Mouse { var location = CGPoint(x: -10_000, y: -10_000) }

    private final class FakeDockHold: DockHolding {
        var held: [(pid: pid_t, dock: CGRect)] = []
        var releases = 0
        func hold(dockPID: pid_t, dock: CGRect) { held.append((dockPID, dock)) }
        func release() { releases += 1 }
    }

    private func make(
        source: WindowSource = FakeWindowSource(),
        thumbnails: ThumbnailStore = ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])),
        order: @escaping ([WindowInfo]) -> [WindowInfo] = { $0 },
        dockList: @escaping () -> (pid: pid_t, frame: CGRect)? = { nil },
        dockHold: FakeDockHold = FakeDockHold()
    ) -> (DockPreviewController, FakeWindowFocuser, Mouse) {
        let focuser = FakeWindowFocuser()
        let mouse = Mouse()
        mouse.location = iconCenter  // resting on the icon, as when the preview opens
        let controller = DockPreviewController(
            source: source,
            thumbnails: thumbnails,
            focuser: focuser,
            order: order,
            dockList: dockList,
            dockHold: dockHold,
            mouseLocation: { mouse.location }
        )
        return (controller, focuser, mouse)
    }

    /// One app (pid 7) with windows on this desktop, another desktop, minimized and hidden.
    private struct ManyWindowsSource: WindowSource {
        func snapshot() -> WindowListSnapshot {
            WindowListSnapshot(windows: [
                WindowInfo(id: 1, pid: 7, appName: "Finder", title: "A", location: .desktops([1])),
                WindowInfo(id: 2, pid: 8, appName: "Other", title: "", location: .desktops([1])),
                WindowInfo(id: 3, pid: 7, appName: "Finder", title: "B", location: .desktops([2])),
                WindowInfo(id: 4, pid: 7, appName: "Finder", title: "C", location: .minimized),
            ])
        }
    }

    private var iconCenter: CGPoint {
        let height = NSScreen.screens.first?.frame.height ?? 1000
        let appKit = DockPreviewPlacement.appKitFrame(fromAccessibility: icon, mainScreenHeight: height)
        return CGPoint(x: appKit.midX, y: appKit.midY)
    }

    private var icon: CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 1000
        return CGRect(x: 500, y: height - 60, width: 48, height: 48)
    }

    private func hover(_ controller: DockPreviewController, _ pid: pid_t?) {
        controller.hoverChanged(.app(name: "App", pid: pid), accessibilityFrame: icon)
    }

    private func waitPastDelay() async {
        try? await Task.sleep(for: DockPreviewController.showDelay + .milliseconds(150))
    }

    @Test func showsTheAppsWindowsAfterTheMouseRests() async {
        let (controller, _, _) = make()
        hover(controller, 101)
        #expect(!controller.isPanelVisible)
        await waitPastDelay()
        #expect(controller.isPanelVisible)
        #expect(controller.model.windows.map(\.id) == [101])
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }

    @Test func passingOverAnIconShowsNothing() async {
        let (controller, _, _) = make()
        hover(controller, 101)
        try? await Task.sleep(for: .milliseconds(100))
        controller.hoverChanged(nil, accessibilityFrame: nil)
        await waitPastDelay()
        #expect(!controller.isPanelVisible)
    }

    @Test func appsWithoutWindowsOrNotRunningShowNothing() async {
        let (controller, _, _) = make()
        hover(controller, 999)
        await waitPastDelay()
        #expect(!controller.isPanelVisible)
        hover(controller, nil)
        await waitPastDelay()
        #expect(!controller.isPanelVisible)
    }

    @Test func staysOpenWhileTheMouseIsOnThePreviewAndClosesWhenItLeaves() async {
        let (controller, _, mouse) = make()
        hover(controller, 101)
        await waitPastDelay()
        controller.hoverChanged(nil, accessibilityFrame: nil)
        mouse.location = CGPoint(x: iconCenter.x, y: iconCenter.y + 30)
        controller.checkMouse()
        #expect(controller.isPanelVisible, "the mouse is between the icon and the preview")
        mouse.location = CGPoint(x: -10_000, y: -10_000)
        controller.checkMouse()
        #expect(!controller.isPanelVisible)
    }

    @Test func movingToAnotherAppIconSwitchesThePreviewAtOnce() async {
        let (controller, _, _) = make()
        hover(controller, 101)
        await waitPastDelay()
        hover(controller, 102)
        #expect(controller.isPanelVisible)
        #expect(controller.model.windows.map(\.id) == [102])
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
        #expect(!controller.isPanelVisible, "a non-app item closes it")
    }

    @Test func clickingAWindowSwitchesToItAndCloses() async throws {
        let (controller, focuser, _) = make()
        hover(controller, 101)
        await waitPastDelay()
        let window = try #require(controller.model.windows.first)
        controller.select(window)
        #expect(focuser.focused == [101])
        #expect(!controller.isPanelVisible)
    }

    @Test func closesWhenTheMouseLeavesEvenIfTheDockStillReportsTheIcon() async {
        let (controller, _, mouse) = make()
        hover(controller, 101)
        await waitPastDelay()
        mouse.location = iconCenter
        controller.checkMouse()
        #expect(controller.isPanelVisible)
        mouse.location = CGPoint(x: -10_000, y: -10_000)
        controller.checkMouse()
        #expect(!controller.isPanelVisible)
    }

    @Test func movingToAnAppWithoutWindowsOrNotRunningCloses() async {
        let (controller, _, _) = make()
        hover(controller, 101)
        await waitPastDelay()
        hover(controller, 999)
        #expect(!controller.isPanelVisible)
        hover(controller, 101)
        await waitPastDelay()
        hover(controller, nil)
        #expect(!controller.isPanelVisible)
    }

    @Test func movingOnBeforeTheDelayShowsOnlyTheLastAppAfterItsOwnDelay() async {
        let (controller, _, _) = make()
        hover(controller, 101)
        try? await Task.sleep(for: .milliseconds(120))
        hover(controller, 102)
        try? await Task.sleep(for: .milliseconds(120))
        #expect(!controller.isPanelVisible, "102 hasn't been rested on for 0.2 s yet")
        for _ in 0..<20 where !controller.isPanelVisible {
            try? await Task.sleep(for: .milliseconds(100))
        }
        #expect(controller.model.windows.map(\.id) == [102])
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }

    @Test func noIconFrameMeansNoPreview() async {
        let (controller, _, _) = make()
        controller.hoverChanged(.app(name: "App", pid: 101), accessibilityFrame: nil)
        await waitPastDelay()
        #expect(!controller.isPanelVisible)
    }

    @Test func showsEveryWindowOfTheAppInTheSwitchersOrder() async {
        let (controller, _, _) = make(source: ManyWindowsSource(), order: { $0.reversed() })
        hover(controller, 7)
        await waitPastDelay()
        #expect(controller.model.windows.map(\.id) == [4, 3, 1], "minimized and other-desktop windows too, recent first")
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }

    @Test func startsTakingPicturesAsSoonAsTheMouseLandsOnTheIcon() async {
        let store = ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: []))
        let (controller, _, _) = make(thumbnails: store)
        hover(controller, 101)
        try? await Task.sleep(for: DockPreviewController.prepareDelay + .milliseconds(50))
        await store.waitForRefresh()
        #expect(!controller.isPanelVisible)
        #expect(store.images[101] != nil, "ready before the preview opens")
        controller.hoverChanged(nil, accessibilityFrame: nil)
    }

    @Test func keepsTheDockUpWhileOpenAndLetsItGoOnClose() async {
        let hold = FakeDockHold()
        let dock = CGRect(x: 400, y: 2000, width: 600, height: 57)
        let (controller, _, mouse) = make(dockList: { (42, dock) }, dockHold: hold)
        hover(controller, 101)
        await waitPastDelay()
        #expect(hold.held.count == 1)
        #expect(hold.held.first?.pid == 42)
        #expect(hold.held.first?.dock == dock)
        mouse.location = CGPoint(x: -10_000, y: -10_000)
        controller.checkMouse()
        #expect(!controller.isPanelVisible)
        #expect(hold.releases == 1)
    }

    @Test func placesThePreviewAboveWhereAnAutoHidingDockSettles() async throws {
        let height = NSScreen.screens.first?.frame.height ?? 1000
        // The Dock is still hidden below the screen (Accessibility y = screen height) when the hover arrives.
        let hiddenDock = CGRect(x: 400, y: height, width: 600, height: 57)
        let (controller, _, _) = make(dockList: { (42, hiddenDock) })
        controller.hoverChanged(.app(name: "App", pid: 101), accessibilityFrame: CGRect(x: 500, y: height, width: 45, height: 57))
        await waitPastDelay()
        let settled = try #require(controller.shownIconFrame)
        #expect(settled.minY == (NSScreen.screens.first?.frame.minY ?? 0))
        #expect(settled.height == 57)
        #expect(settled.minX == 500)
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }

    @Test func lettingGoOfTheDockOnEveryWayOfClosing() async throws {
        let hold = FakeDockHold()
        let (controller, _, _) = make(dockList: { (42, CGRect(x: 400, y: 2000, width: 600, height: 57)) }, dockHold: hold)
        hover(controller, 101)
        await waitPastDelay()
        controller.select(try #require(controller.model.windows.first))
        #expect(hold.releases == 1, "clicking a picture")
        hover(controller, 102)
        await waitPastDelay()
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
        #expect(hold.releases == 2, "moving onto the Trash")
    }

    @Test func ignoresTheIconUnderTheMouseWhileTheMouseIsInThePreview() async {
        let (controller, _, mouse) = make()
        hover(controller, 101)
        await waitPastDelay()
        mouse.location = CGPoint(x: iconCenter.x, y: iconCenter.y + 80)  // inside the preview above the icon
        hover(controller, 102)
        #expect(controller.model.windows.map(\.id) == [101])
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }

    @Test func comingBackToTheSameIconShowsItsCurrentWindows() async {
        final class Changing: WindowSource {
            var windows = [WindowInfo(id: 1, pid: 7, appName: "Finder", title: "A", location: .desktops([1]))]
            func snapshot() -> WindowListSnapshot { WindowListSnapshot(windows: windows) }
        }
        let source = Changing()
        let (controller, _, _) = make(source: source)
        hover(controller, 7)
        await waitPastDelay()
        source.windows.append(WindowInfo(id: 2, pid: 7, appName: "Finder", title: "B", location: .desktops([1])))
        controller.hoverChanged(nil, accessibilityFrame: nil)
        hover(controller, 7)
        #expect(controller.model.windows.map(\.id) == [1, 2])
        controller.hoverChanged(.other(title: "Trash"), accessibilityFrame: nil)
    }
}
