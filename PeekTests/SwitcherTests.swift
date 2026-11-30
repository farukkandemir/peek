import CoreGraphics
import Foundation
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
        model.start(with: [window(1), window(2), window(3)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 2)
    }

    @Test func backwardsStartsOnTheLastWindow() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], backwards: true, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 3)
    }

    @Test func withOneWindowSelectsIt() {
        let model = SwitcherModel()
        model.start(with: [window(1)], backwards: false, currentWindowID: 1)
        #expect(model.selectedWindow?.id == 1)
    }

    @Test func withNoWindowsSelectsNothing() {
        let model = SwitcherModel()
        model.start(with: [], backwards: false, currentWindowID: nil)
        model.moveNext()
        model.movePrevious()
        #expect(model.selectedWindow == nil)
    }

    @Test func startsOnTheFirstWindowWhenItIsNotTheOneInFront() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2)], backwards: false, currentWindowID: nil)
        #expect(model.selectedWindow?.id == 1)
        model.start(with: [window(1), window(2)], backwards: false, currentWindowID: 9)
        #expect(model.selectedWindow?.id == 1)
    }

    @Test func movingWrapsAroundBothWays() {
        let model = SwitcherModel()
        model.start(with: [window(1), window(2), window(3)], backwards: false, currentWindowID: 1)
        model.moveNext()
        model.moveNext()
        #expect(model.selectedWindow?.id == 1)
        model.movePrevious()
        #expect(model.selectedWindow?.id == 3)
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

    @Test func aQuickTapSwitchesToThePreviousWindowWithoutShowingThePanel() async {
        let (controller, focuser) = makeController()
        controller.handle(.open(backwards: false))
        controller.handle(.commit)
        #expect(focuser.focused == [102])
        try? await Task.sleep(for: SwitcherController.showDelay + .milliseconds(100))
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

    @Test func showsThePanelAfterAShortHold() async {
        let (controller, _) = makeController()
        controller.handle(.open(backwards: false))
        #expect(!controller.isPanelVisible)
        try? await Task.sleep(for: SwitcherController.showDelay + .milliseconds(100))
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
        #expect(focuser.focused == [103])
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
        #expect(KeyboardTap.event(type: .flagsChanged, keyCode: 0, flags: [.maskCommand, .maskControl])
            == .modifiersChanged([.command, .control]))
    }

    @Test func ignoresOtherKeysAndKeyUps() {
        #expect(KeyboardTap.event(type: .keyDown, keyCode: 0, flags: [.maskAlternate]) == nil)
        #expect(KeyboardTap.event(type: .keyUp, keyCode: KeyboardTap.tabKeyCode, flags: [.maskAlternate]) == nil)
    }
}
