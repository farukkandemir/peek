import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Peek

@MainActor
struct SwitcherKeysTests {
    private typealias Keys = SwitcherKeys

    private func run(_ events: [Keys.Event], trigger: Keys.Modifiers = .option) -> [Keys.Action?] {
        var keys = Keys(trigger: trigger)
        return events.map { keys.handle($0).action }
    }

    @Test func holdTapTapReleaseOpensMovesAndSwitches() {
        let actions = run([.tab([.option]), .tab([.option]), .modifiersChanged([])])
        #expect(actions == [.open(backwards: false), .next, .commit])
    }

    @Test func shiftGoesBackwards() {
        let actions = run([.tab([.option, .shift]), .tab([.option, .shift]), .tab([.option]), .modifiersChanged([])])
        #expect(actions == [.open(backwards: true), .previous, .next, .commit])
    }

    @Test func escapeCancelsAndTheNextReleaseDoesNothing() {
        let actions = run([.tab([.option]), .escape, .modifiersChanged([])])
        #expect(actions == [.open(backwards: false), .cancel, nil])
    }

    @Test func pressingShiftWhileOpenDoesNotSwitch() {
        let actions = run([.tab([.option]), .modifiersChanged([.option, .shift]), .modifiersChanged([.option])])
        #expect(actions == [.open(backwards: false), nil, nil])
    }

    @Test func ignoresTabWithoutTheTriggerOrWithOtherModifiers() {
        let actions = run([.tab([]), .tab([.shift]), .tab([.option, .command]), .tab([.option, .control]), .escape, .modifiersChanged([])])
        #expect(actions == [nil, nil, nil, nil, nil, nil])
    }

    @Test func finishesTheSwitchWhenTheReleaseWentMissing() {
        var keys = Keys(trigger: .option)
        _ = keys.handle(.tab([.option]))
        let late = keys.handle(.tab([]))
        #expect(late.action == .commit)
        #expect(late.swallow == false)
        #expect(!keys.isActive)
    }

    @Test func hidesOnlyTheKeysItUses() {
        var keys = Keys(trigger: .option)
        #expect(keys.handle(.tab([])).swallow == false)
        #expect(keys.handle(.escape).swallow == false)
        #expect(keys.handle(.tab([.option])).swallow == true)
        #expect(keys.handle(.tab([.option])).swallow == true)
        #expect(keys.handle(.escape).swallow == true)
        #expect(keys.handle(.modifiersChanged([])).swallow == false)
    }

    @Test func graveFlipsTabsOnlyWhileOpen() {
        var keys = Keys(trigger: .option)
        #expect(keys.handle(.grave) == (nil, false))
        _ = keys.handle(.tab([.option]))
        #expect(keys.handle(.grave) == (.toggleTab, true))
        #expect(keys.handle(.grave) == (.toggleTab, true))
        #expect(keys.isActive)
        _ = keys.handle(.modifiersChanged([]))
        #expect(keys.handle(.grave) == (nil, false))
    }

    @Test func worksWithCommandAsTheTrigger() {
        let actions = run([.tab([.option]), .tab([.command]), .modifiersChanged([])], trigger: .command)
        #expect(actions == [nil, .open(backwards: false), .commit])
    }
}

private func window(_ id: CGWindowID) -> WindowInfo {
    WindowInfo(id: id, pid: 1, appName: "App", title: "", location: .desktops([1]))
}

@MainActor
struct SwitcherModelTests {
    @Test func startsOnThePreviousWindowSoAQuickTapFlipsBetweenTheLastTwo() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(2), window(3)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 2)
    }

    @Test func backwardsStartsOnTheLastWindow() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(2), window(3)], backwards: true, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func withOneWindowSelectsIt() {
        let model = SwitcherModel()
        model.start(with: [window(1)], thisDesktop: [window(1)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 1)
    }

    @Test func withNoWindowsSelectsNothing() {
        let model = SwitcherModel()
        model.start(with: [], thisDesktop: [], backwards: false, currentWindowID: nil)
        model.moveNext()
        model.movePrevious()
        #expect(model.selectedWindow == nil)
    }

    @Test func startsOnTheFirstWindowWhenItIsNotTheOneInFront() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2)], thisDesktop: [window(1), window(2)], backwards: false, currentWindowID: nil)
        #expect(model.selectedWindow?.id == 1)
        model.start(with: [window(1), window(2)], thisDesktop: [window(1), window(2)], backwards: false, currentWindowID: 9)
        #expect(model.selectedWindow?.id == 1)
    }

    @Test func opensOnThisDesktopAndFlipsToAllDesktops() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(3)], backwards: false, currentWindowID: 1)
        #expect(model.tab == .thisDesktop)
        #expect(model.windows.map(\.id) == [1, 3])
        model.show(.allDesktops)
        #expect(model.windows.map(\.id) == [1, 2, 3])
    }

    @Test func flippingTabsKeepsTheHighlightedWindowWhenTheNewTabHasIt() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(3)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 3)
        model.show(.allDesktops)
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func flippingToATabWithoutTheHighlightedWindowStartsOver() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(3)], backwards: false, currentWindowID: 1)
        model.show(.allDesktops)
        model.movePrevious()
        #expect(model.selectedWindow?.id == 2)
        model.show(.thisDesktop)
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func flippingFromAnEmptyThisDesktopHighlightsAWindow() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2)], thisDesktop: [], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow == nil)
        model.show(.allDesktops)
        #expect(model.selectedWindow?.id == 2)
    }

    @Test func movingAfterAFlipWrapsWithinTheNewTab() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(3)], backwards: false, currentWindowID: 1)
        model.show(.allDesktops)
        model.moveNext()
        #expect(model.selectedWindow?.id == 1)
        model.show(.thisDesktop)
        model.movePrevious()
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func aQuickSwitchPicksFromEveryDesktop() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(3)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 3)
        #expect(model.quickSwitchWindow?.id == 2)
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1)], backwards: true, currentWindowID: 1)
        #expect(model.quickSwitchWindow?.id == 3)
        model.clear()
        #expect(model.quickSwitchWindow == nil)
    }

    @Test func everyOpenStartsOnThisDesktop() {
        let model = SwitcherModel()
        model.start(with: [window(1)], thisDesktop: [], backwards: false, currentWindowID: nil)
        model.show(.allDesktops)
        model.clear()
        model.start(with: [window(1)], thisDesktop: [], backwards: false, currentWindowID: nil)
        #expect(model.tab == .thisDesktop)
        #expect(model.windows.isEmpty)
        #expect(model.selectedWindow == nil)
    }

    @Test func movingWrapsAroundBothWays() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], thisDesktop: [window(1), window(2), window(3)], backwards: false, currentWindowID: 1)
        model.moveNext()
        model.moveNext()
        #expect(model.selectedWindow?.id == 1)
        model.movePrevious()
        #expect(model.selectedWindow?.id == 3)
    }
}

@MainActor
struct SwitcherModelRemoveTests {
    private func started(_ ids: [CGWindowID], selecting index: Int) -> SwitcherModel {
        let model = SwitcherModel()
        let windows = ids.map(window)
        model.start(with: windows, thisDesktop: windows, backwards: false, currentWindowID: nil)
        for _ in 0..<index { model.moveNext() }
        return model
    }

    @Test func aClosedWindowLeavesAndTheHighlightStaysOnItsWindow() {
        let model = started([1, 2, 3], selecting: 2)
        model.remove([1])
        #expect(model.windows.map(\.id) == [2, 3])
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func closingTheHighlightedWindowMovesTheHighlightToTheNextOne() {
        let model = started([1, 2, 3], selecting: 1)
        model.remove([2])
        #expect(model.selectedWindow?.id == 3)
        model.remove([3])
        #expect(model.selectedWindow?.id == 1, "the last one closed: the new last one")
        model.remove([1])
        #expect(model.windows.isEmpty)
        #expect(model.selectedWindow == nil)
    }

    @Test func whenSeveralCloseAtOnceTheHighlightGoesToTheWindowAfterIt() {
        let model = started([1, 2, 3, 4, 5], selecting: 2)
        model.remove([1, 3])
        #expect(model.windows.map(\.id) == [2, 4, 5])
        #expect(model.selectedWindow?.id == 4)
    }

    @Test func aWindowClosingOnTheOtherTabIsGoneWhenYouFlipToIt() {
        let model = SwitcherModel()
        let all = [1, 2, 3].map(window)
        model.start(with: all, thisDesktop: [all[0]], backwards: false, currentWindowID: nil)
        model.remove([2])
        model.show(.allDesktops)
        #expect(model.windows.map(\.id) == [1, 3])
        #expect(model.selectedWindow?.id == 1)
    }

    @Test func aClosedQuickSwitchWindowIsForgotten() {
        let model = started([1, 2], selecting: 0)
        #expect(model.quickSwitchWindow?.id == 1)
        model.remove([1])
        #expect(model.quickSwitchWindow == nil)
    }
}

@MainActor
struct SwitcherLayoutTests {
    @Test func countsTheRowsThatFitOnTheScreen() {
        #expect(SwitcherView.maxRows(availableHeight: 949) == 5)
        #expect(SwitcherView.maxRows(availableHeight: 300) == 1)
        #expect(SwitcherView.maxRows(availableHeight: 50) == 1, "always at least one")
    }

    @Test func theTileIsAsTallAsTheLayoutAssumes() {
        let tile = SwitcherItem(window: WindowInfo(id: 1, pid: 1, appName: "App", title: "A long title for a window", location: .desktops([1])), image: nil, isSelected: false)
        let size = NSHostingController(rootView: tile).sizeThatFits(in: CGSize(width: 1000, height: 1000))
        #expect(size.height == SwitcherView.itemHeight)
    }

    @Test func tooManyWindowsScrollInsteadOfRunningOffTheScreen() {
        let model = SwitcherModel()
        let panel = SwitcherPanel(model: model, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: []))) { _ in }
        let windows = (1...60).map { window(CGWindowID($0)) }
        model.start(with: windows, thisDesktop: windows, backwards: false, currentWindowID: nil)
        let screen = NSScreen.screens.first?.visibleFrame.height ?? 800
        #expect(panel.contentSize.height <= screen)
        #expect(panel.contentSize.height > SwitcherView.itemHeight)
    }
}

@MainActor
struct RecentWindowsTests {
    @Test func putsRecentlyFocusedWindowsFirstNewestFirst() {
        var recent = RecentWindows()
        recent.noteFocused(3)
        recent.noteFocused(1)
        recent.noteFocused(3)
        #expect(recent.order([window(1), window(2), window(3), window(4)]).map(\.id) == [3, 1, 2, 4])
    }

    @Test func forgetsClosedWindows() {
        var recent = RecentWindows()
        recent.noteFocused(1)
        recent.noteFocused(2)
        #expect(recent.order([window(1)]).map(\.id) == [1])
        #expect(recent.ids == [1])
    }
}

@MainActor
struct SwitcherControllerTests {
    private func makeController(frontmost: CGWindowID? = 101, switchesInstantly: Bool = true) -> (SwitcherController, FakeWindowFocuser) {
        let focuser = FakeWindowFocuser(frontmost: frontmost, switchesInstantly: switchesInstantly)
        let controller = SwitcherController(
            source: FakeWindowSource(),
            thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])),
            focuser: focuser
        )
        return (controller, focuser)
    }

    // The fake list: 101 on Desktop 1 (current), 102 on Desktop 2, 103 minimized, 104 full screen.
    // This Desktop shows 101 and 103. A quick tap picks from every desktop.

    /// The fake list, where windows can be closed.
    private final class ClosingSource: WindowSource {
        var closed: Set<CGWindowID> = []
        func snapshot() -> WindowListSnapshot { FakeWindowSource().snapshot() }
        func existingWindowIDs() -> Set<CGWindowID> { FakeWindowSource().existingWindowIDs().subtracting(closed) }
    }

    @Test func pickingAWindowThatJustClosedGoesToItsApp() {
        let source = ClosingSource()
        let focuser = FakeWindowFocuser(frontmost: 101)
        let controller = SwitcherController(source: source, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])), focuser: focuser)
        controller.handle(.open(backwards: false))
        let target = controller.model.quickSwitchWindow!
        source.closed = [target.id]
        controller.handle(.commit)
        #expect(focuser.focused.isEmpty)
        #expect(focuser.focusedApps == [target.pid])
    }

    @Test func theCheckDropsClosedWindowsFromTheOpenPanel() {
        let source = ClosingSource()
        let controller = SwitcherController(source: source, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])), focuser: FakeWindowFocuser(frontmost: 101))
        controller.handle(.open(backwards: false))
        controller.handle(.toggleTab)
        source.closed = [102]
        controller.removeClosedWindows()
        #expect(!controller.model.windows.map(\.id).contains(102))
        controller.handle(.cancel)
    }

    @Test func aWindowThatClosedJustBeforeThePanelShowsIsNotOnIt() {
        let source = ClosingSource()
        let controller = SwitcherController(source: source, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])), focuser: FakeWindowFocuser(frontmost: 101))
        controller.handle(.open(backwards: false))
        source.closed = [102]
        controller.handle(.toggleTab)  // shows the panel
        #expect(!controller.model.windows.map(\.id).contains(102))
        controller.handle(.cancel)
    }

    @Test func windowsThatCloseWhileThePanelIsUpLeaveIt() async {
        let source = ClosingSource()
        let controller = SwitcherController(source: source, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])), focuser: FakeWindowFocuser(frontmost: 101))
        controller.handle(.open(backwards: false))
        controller.handle(.toggleTab)
        let before = controller.model.windows.map(\.id)
        source.closed = [before[0]]
        try? await Task.sleep(for: SwitcherController.closedWindowCheckInterval * 3)
        #expect(controller.model.windows.map(\.id) == Array(before.dropFirst()))
        controller.handle(.cancel)
    }

    @Test func aQuickTapStopsTakingPicturesNoOneWillSee() async {
        let thumbnails = ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: []))
        let controller = SwitcherController(source: FakeWindowSource(), thumbnails: thumbnails, focuser: FakeWindowFocuser(frontmost: 101))
        controller.handle(.open(backwards: false))
        #expect(thumbnails.isRefreshing)
        controller.handle(.commit)
        #expect(!thumbnails.isRefreshing)
    }

    @Test func thePanelMeasuresTheNewTabRightAwaySoItResizesInOneStep() {
        let model = SwitcherModel()
        let panel = SwitcherPanel(model: model, thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: []))) { _ in }
        let windows = (1...4).map { WindowInfo(id: CGWindowID($0), pid: 1, appName: "App", title: "", location: .desktops([1])) }
        model.start(with: windows, thisDesktop: Array(windows.prefix(1)), backwards: false, currentWindowID: nil)
        let thisDesktop = panel.contentSize
        model.show(.allDesktops)
        let allDesktops = panel.contentSize
        #expect(allDesktops.width > thisDesktop.width, "measured from the model at once, not on the next screen update")
        #expect(allDesktops.width < 5_000 && allDesktops.height < 5_000)
    }

    @Test func aQuickTapSwitchesToThePreviousWindowWithoutShowingThePanel() async {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [102], "102 is on another desktop: a quick tap still reaches it")
        try? await Task.sleep(for: SwitcherController.showDelay + .milliseconds(400))
        #expect(!controller.isPanelVisible)
    }

    @Test func anOldSessionsDelayedShowDoesNotShowTheNextSessionEarly() async {
        let (controller, _) = makeController()
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        try? await Task.sleep(for: .milliseconds(60))
        controller.handle(.open(backwards: false))
        try? await Task.sleep(for: .milliseconds(60))
        #expect(!controller.isPanelVisible)
        controller.handle(.cancel)
    }

    @Test func aQuickFlipBackWorksWhileTheFirstSwitchIsStillInProgress() {
        let (controller, focuser) = makeController(switchesInstantly: false)
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [102, 101])
    }

    @Test func whenTheFrontAppHasNoWindowAQuickTapGoesToTheMostRecentWindow() {
        let (controller, focuser) = makeController(frontmost: nil)
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [101])
    }

    @Test func followsWindowsFocusedOutsidePeekIncludingInsideOneApp() {
        let (controller, focuser) = makeController(frontmost: 104)
        controller.noteFocused(103)
        controller.noteFocused(104)
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [103])
    }

    @Test func twoQuickTapsFlipBackToTheFirstWindow() {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [102, 101])
    }

    @Test func onceThePanelShowsItSwitchesToTheHighlightedWindowOnThisDesktop() async {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        try? await Task.sleep(for: SwitcherController.showDelay + .milliseconds(400))
        #expect(controller.isPanelVisible)
        controller.handle(.commit)
        #expect(focuser.focused == [103])
    }

    @Test func aMinimizedWindowFocusedOnAnotherDesktopLeavesThisDesktop() {
        let focuser = FakeWindowFocuser()
        let controller = SwitcherController(
            source: FakeWindowSource(),
            thumbnails: ThumbnailStore(capturer: FakeThumbnailCapturer(skipped: [])),
            focuser: focuser,
            desktopsOfWindow: { $0 == 103 ? [2] : [] }
        )
        controller.noteFocused(103)
        controller.noteFocused(101)
        controller.handle(.open(backwards: false))
        #expect(controller.model.windows.map(\.id) == [101])
        controller.handle(.cancel)
    }

    @Test func flippingToAllDesktopsShowsThePanelAndReachesOtherDesktops() {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        #expect(controller.model.windows.map(\.id) == [101, 103])
        controller.handle(.toggleTab)
        #expect(controller.isPanelVisible)
        #expect(controller.model.windows.map(\.id) == [101, 102, 103, 104])
        controller.handle(.next)
        controller.handle(.commit)
        #expect(focuser.focused == [104])
    }

    @Test func aFlipWithNothingOpenDoesNothing() {
        let (controller, focuser) = makeController()
        controller.handle(.toggleTab)
        #expect(!controller.isPanelVisible)
        controller.handle(.commit)
        #expect(focuser.focused.isEmpty)
    }

    @Test func showsThePanelAfterAShortHold() async {
        let (controller, _) = makeController()
        controller.handle(.open(backwards: false))
        #expect(!controller.isPanelVisible)
        try? await Task.sleep(for: SwitcherController.showDelay + .milliseconds(400))
        #expect(controller.isPanelVisible)
        controller.handle(.cancel)
        #expect(!controller.isPanelVisible)
    }

    @Test func aSecondTabShowsThePanelAtOnceAndMovesOn() {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        controller.handle(.next)
        #expect(controller.isPanelVisible)
        controller.handle(.commit)
        #expect(focuser.focused == [101])
        #expect(!controller.isPanelVisible)
    }

    @Test func cancelSwitchesNowhere() {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: true))
        controller.handle(.cancel)
        controller.handle(.commit)
        #expect(focuser.focused.isEmpty)
    }
}

@MainActor
struct WindowFocuserFactoryTests {
    @Test func usesTheFakeOnlyWithTheFakeWindowList() throws {
        let suite = "PeekTests.focuserFactory"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(WindowFocuserFactory.make(defaults: defaults) is SystemWindowFocuser)
        defaults.set(true, forKey: "PeekFakeWindowList")
        #expect(WindowFocuserFactory.make(defaults: defaults) is FakeWindowFocuser)
    }
}

@MainActor
struct KeyboardTapMappingTests {
    @Test func mapsTabEscapeAndModifierChanges() {
        #expect(KeyboardTap.event(type: .keyDown, keyCode: KeyboardTap.tabKeyCode, flags: [.maskAlternate, .maskShift])
            == .tab([.option, .shift]))
        #expect(KeyboardTap.event(type: .keyDown, keyCode: KeyboardTap.escapeKeyCode, flags: []) == .escape)
        #expect(KeyboardTap.event(type: .keyDown, keyCode: 50, flags: [.maskAlternate]) == .grave)
        #expect(KeyboardTap.event(type: .keyDown, keyCode: 10, flags: [.maskAlternate]) == .grave, "ISO keyboards")
        #expect(KeyboardTap.event(type: .flagsChanged, keyCode: 0, flags: [.maskCommand, .maskControl])
            == .modifiersChanged([.command, .control]))
    }

    @Test func ignoresOtherKeysAndKeyUps() {
        #expect(KeyboardTap.event(type: .keyDown, keyCode: 0, flags: [.maskAlternate]) == nil)
        #expect(KeyboardTap.event(type: .keyUp, keyCode: KeyboardTap.tabKeyCode, flags: [.maskAlternate]) == nil)
    }
}
