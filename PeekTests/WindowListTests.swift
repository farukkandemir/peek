import CoreGraphics
import Foundation
import Testing
@testable import Peek

private func raw(
    id: CGWindowID = 1,
    app: String = "Safari",
    title: String? = "Apple",
    layer: Int = 0,
    alpha: Double = 1,
    size: CGSize = CGSize(width: 800, height: 600),
    spaces: [CGSSpaceID] = [1],
    regular: Bool = true,
    own: Bool = false,
    axAvailable: Bool = true,
    accessibility: AccessibilityFacts? = AccessibilityFacts(title: "Apple", subrole: "AXStandardWindow", isMinimized: false),
    check: OtherDesktopCheck = .unchecked
) -> RawWindow {
    RawWindow(
        id: id, pid: 42, appName: app, windowServerTitle: title, layer: layer, alpha: alpha, size: size,
        spaceIDs: spaces, isRegularApp: regular, isOwnApp: own,
        isAccessibilityAvailable: axAvailable, accessibility: accessibility, otherDesktopCheck: check
    )
}

@MainActor
struct WindowFilterTests {
    private let current: Set<CGSSpaceID> = [1]

    @Test func keepsAStandardWindowSeenByAccessibility() {
        #expect(WindowFilter.verdict(for: raw(), currentSpaceIDs: current) == .included)
    }

    @Test func keepsAWindowOnAnotherDesktopThatAccessibilityCannotSee() {
        let window = raw(spaces: [2], accessibility: nil)
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
    }

    @Test func dropsAHelperOnAnotherDesktopOnceTheCheckFindsNoWindow() {
        // Chrome's hidden 1041×89 address-bar dropdown, seen from another desktop.
        let helper = raw(title: "", size: CGSize(width: 1041, height: 89), spaces: [2], accessibility: nil, check: .notAWindow)
        #expect(WindowFilter.verdict(for: helper, currentSpaceIDs: current)
            == .excluded("unknown to Accessibility (checked on its desktop)"))
    }

    @Test func judgesAWindowOnAnotherDesktopByItsCheckedSubrole() {
        let window = raw(spaces: [2], accessibility: nil, check: .found(subrole: "AXStandardWindow"))
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
        let odd = raw(spaces: [2], accessibility: nil, check: .found(subrole: "AXUnknown"))
        #expect(WindowFilter.verdict(for: odd, currentSpaceIDs: current)
            == .excluded("Accessibility subrole AXUnknown (checked on its desktop)"))
    }

    @Test func onlyUncheckedWindowsAccessibilityCannotSeeNeedTheCheck() {
        #expect(WindowListBuilder.needsOtherDesktopCheck(raw(spaces: [2], accessibility: nil), currentSpaceIDs: current))
        #expect(!WindowListBuilder.needsOtherDesktopCheck(raw(spaces: [2]), currentSpaceIDs: current), "Accessibility sees it")
        #expect(!WindowListBuilder.needsOtherDesktopCheck(
            raw(spaces: [2], accessibility: nil, check: .notAWindow), currentSpaceIDs: current), "already checked")
        #expect(!WindowListBuilder.needsOtherDesktopCheck(
            raw(spaces: [2], axAvailable: false, accessibility: nil), currentSpaceIDs: current), "app not answering")
        #expect(!WindowListBuilder.needsOtherDesktopCheck(
            raw(size: CGSize(width: 1512, height: 33), spaces: [2], accessibility: nil), currentSpaceIDs: current), "already dropped")
        #expect(!WindowListBuilder.needsOtherDesktopCheck(raw(spaces: [1], accessibility: nil), currentSpaceIDs: current),
                "on this desktop: already dropped")
    }

    @Test func whatAccessibilitySeesNowWinsOverAnEarlierCheck() {
        let window = raw(spaces: [1], check: .notAWindow)
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
    }

    @Test func keepsAMinimizedWindow() {
        let window = raw(spaces: [], accessibility: AccessibilityFacts(title: "Draft", subrole: "AXStandardWindow", isMinimized: true))
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
    }

    @Test func keepsADialogWindowLikeAMessagesConversation() {
        let window = raw(accessibility: AccessibilityFacts(title: "Chat", subrole: "AXDialog", isMinimized: false))
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
    }

    @Test func keepsWindowsOnThisDesktopWhenTheAppDidNotAnswerAccessibility() {
        let window = raw(spaces: [1], axAvailable: false, accessibility: nil)
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .included)
    }

    @Test func keepsAWindowOnSeveralDesktopsIncludingThisOneOnlyIfAccessibilitySeesIt() {
        #expect(WindowFilter.verdict(for: raw(spaces: [2, 1]), currentSpaceIDs: current) == .included)
        #expect(WindowFilter.verdict(for: raw(spaces: [2, 1], accessibility: nil), currentSpaceIDs: current)
            == .excluded("on this desktop but unknown to Accessibility"))
    }

    @Test(arguments: [
        (raw(spaces: [], axAvailable: false, accessibility: nil), "on no desktop; Accessibility unavailable"),
        (raw(own: true), "Peek's own window"),
        (raw(regular: false), "app has no Dock icon"),
        (raw(layer: 25), "not a normal window layer (25)"),
        (raw(alpha: 0), "fully transparent"),
        (raw(size: CGSize(width: 800, height: 20)), "smaller than 50 pt"),
        (raw(accessibility: AccessibilityFacts(title: nil, subrole: "AXFloatingWindow", isMinimized: false)), "Accessibility subrole AXFloatingWindow"),
        (raw(accessibility: AccessibilityFacts(title: nil, subrole: nil, isMinimized: false)), "Accessibility subrole none"),
        (raw(spaces: [], accessibility: nil), "on no desktop and unknown to Accessibility"),
        (raw(spaces: [1], accessibility: nil), "on this desktop but unknown to Accessibility"),
    ])
    func dropsJunkWindowsWithAReason(window: RawWindow, reason: String) {
        #expect(WindowFilter.verdict(for: window, currentSpaceIDs: current) == .excluded(reason))
    }
}

@MainActor
struct WindowListBuilderTests {
    private let desktops = [
        Desktop(id: 1, label: "Desktop 1", isCurrent: true),
        Desktop(id: 2, label: "Desktop 2", isCurrent: false),
    ]

    @Test func splitsWindowsAndKeepsFrontToBackOrder() {
        let snapshot = WindowListBuilder.build(
            raw: [raw(id: 3), raw(id: 9, regular: false), raw(id: 1, spaces: [2], accessibility: nil)],
            desktops: desktops
        )
        #expect(snapshot.windows.map(\.id) == [3, 1])
        #expect(snapshot.excluded.map(\.id) == [9])
        #expect(snapshot.excluded.first?.reason == "app has no Dock icon")
    }

    @Test func prefersTheAccessibilityTitleAndFallsBackToTheWindowServerTitle() {
        let snapshot = WindowListBuilder.build(raw: [
            raw(id: 1, title: "server", accessibility: AccessibilityFacts(title: "ax", subrole: "AXStandardWindow", isMinimized: false)),
            raw(id: 2, title: "server", accessibility: AccessibilityFacts(title: "", subrole: "AXStandardWindow", isMinimized: false)),
            raw(id: 3, title: nil, spaces: [2], accessibility: nil),
        ], desktops: desktops)
        #expect(snapshot.windows.map(\.title) == ["ax", "server", ""])
    }

    @Test func placesEachWindowOnItsDesktopOrAsMinimized() {
        let snapshot = WindowListBuilder.build(raw: [
            raw(id: 1, spaces: [1]),
            raw(id: 2, spaces: [2], accessibility: nil),
            raw(id: 3, spaces: [], accessibility: AccessibilityFacts(title: "x", subrole: "AXStandardWindow", isMinimized: true)),
            raw(id: 4, spaces: []),
        ], desktops: desktops)
        #expect(snapshot.windows.map(\.location) == [.desktops([1]), .desktops([2]), .minimized, .unknown])
        #expect(snapshot.windows.map { snapshot.label(for: $0.location) } == ["Desktop 1", "Desktop 2", "Minimized", "Unknown"])
    }

    @Test func labelsAWindowOnSeveralDesktops() {
        let desktops = self.desktops + [
            Desktop(id: 3, label: "Desktop 3", isCurrent: false),
            Desktop(id: 9, label: "Full Screen", isCurrent: false, isFullscreen: true),
        ]
        let snapshot = WindowListSnapshot(desktops: desktops)
        #expect(snapshot.label(for: .desktops([1, 2, 3])) == "All Desktops")
        #expect(snapshot.label(for: .desktops([1, 3])) == "Desktop 1, Desktop 3")
    }

    @Test func labelsAnUnlistedDesktopByItsID() {
        #expect(WindowListSnapshot(desktops: desktops).label(for: .desktops([77])) == "Desktop 77")
    }
}

@MainActor
struct DesktopParserTests {
    private func space(_ id: Int, type: Int = 0) -> [String: Any] {
        ["ManagedSpaceID": NSNumber(value: id), "type": NSNumber(value: type)]
    }

    @Test func numbersDesktopsInOrderAndMarksTheCurrentOne() {
        let displays: [[String: Any]] = [[
            "Current Space": space(20),
            "Spaces": [space(10), space(20), space(30, type: 4), space(40)],
        ]]
        let desktops = DesktopParser.desktops(from: displays)
        #expect(desktops.map(\.id) == [10, 20, 30, 40])
        #expect(desktops.map(\.label) == ["Desktop 1", "Desktop 2", "Full Screen", "Desktop 3"])
        #expect(desktops.map(\.isCurrent) == [false, true, false, false])
    }

    @Test func keepsCountingAcrossDisplaysAndSkipsBadEntries() {
        let displays: [[String: Any]] = [
            ["Current Space": space(1), "Spaces": [space(1), ["type": NSNumber(value: 0)]]],
            ["Current Space": space(2), "Spaces": [space(2)]],
        ]
        let desktops = DesktopParser.desktops(from: displays)
        #expect(desktops.map(\.label) == ["Desktop 1", "Desktop 2"])
        #expect(desktops.map(\.isCurrent) == [true, true])
    }

    @Test func marksAFullScreenDesktopAsCurrentWhenItIs() {
        let displays: [[String: Any]] = [["Current Space": space(30), "Spaces": [space(10), space(30, type: 4)]]]
        let desktops = DesktopParser.desktops(from: displays)
        #expect(desktops.map(\.isFullscreen) == [false, true])
        #expect(desktops.map(\.isCurrent) == [false, true])
    }

    @Test func returnsNothingForAnEmptyList() {
        #expect(DesktopParser.desktops(from: []).isEmpty)
    }
}

@MainActor
struct WindowSourceFactoryTests {
    @Test func usesTheFakeOnlyWhenTheLaunchArgumentIsSet() throws {
        let suite = "PeekTests.windowSourceFactory"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(WindowSourceFactory.make(defaults: defaults) is SystemWindowSource)
        defaults.set(true, forKey: "PeekFakeWindowList")
        #expect(WindowSourceFactory.make(defaults: defaults) is FakeWindowSource)
    }
}

@MainActor
struct OtherDesktopWindowCheckerTests {
    private typealias Candidate = OtherDesktopWindowChecker.Candidate

    private final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var ids: [CGWindowID] = []
        func add(_ id: CGWindowID) { lock.withLock { ids.append(id) } }
        var all: [CGWindowID] { lock.withLock { ids } }
    }

    /// 1 is a real window, 2 a helper, 3 belongs to a frozen app, 4's subrole can't be read.
    private func make(_ calls: Calls, now: @escaping () -> ContinuousClock.Instant = { .now }) -> OtherDesktopWindowChecker {
        OtherDesktopWindowChecker(lookup: { _, id in
            calls.add(id)
            switch id {
            case 1: return .found(subrole: "AXStandardWindow")
            case 2: return .notFound
            default: return .unsure
            }
        }, now: now)
    }

    private func helper(_ id: CGWindowID, pid: pid_t = 42, titled: Bool = false) -> Candidate {
        Candidate(pid: pid, id: id, hasTitle: titled)
    }

    @Test func checksEachWindowOnceAndRemembersTheAnswer() async {
        let calls = Calls()
        let checker = make(calls)
        #expect(checker.result(for: 1) == .unchecked)
        checker.update(alive: [1: 42, 2: 42], toCheck: [helper(1), helper(2)])
        checker.update(alive: [1: 42, 2: 42], toCheck: [helper(1), helper(2)])
        await checker.waitUntilIdle()
        #expect(checker.result(for: 1) == .found(subrole: "AXStandardWindow"))
        #expect(checker.result(for: 2) == .notAWindow)
        checker.update(alive: [1: 42, 2: 42], toCheck: [helper(1), helper(2)])
        await checker.waitUntilIdle()
        #expect(calls.all == [1, 2])
    }

    @Test func neverHidesAWindowBecauseItsAppWasTooSlowAndTriesAgainAMinuteLater() async {
        let calls = Calls()
        var now = ContinuousClock.now
        let checker = make(calls, now: { now })
        checker.update(alive: [3: 42, 4: 42], toCheck: [helper(3), helper(4)])
        await checker.waitUntilIdle()
        #expect(checker.result(for: 3) == .unchecked)
        #expect(checker.result(for: 4) == .unchecked)
        checker.update(alive: [3: 42, 4: 42], toCheck: [helper(3), helper(4)])
        await checker.waitUntilIdle()
        #expect(calls.all == [3, 4], "not again right away")
        now += OtherDesktopWindowChecker.retryAfter
        checker.update(alive: [3: 42, 4: 42], toCheck: [helper(3), helper(4)])
        await checker.waitUntilIdle()
        #expect(calls.all == [3, 4, 3, 4], "a minute later")
    }

    @Test func aTitledWindowThatWasntFoundStaysShown() async {
        let checker = make(Calls())
        checker.update(alive: [2: 42], toCheck: [helper(2, titled: true)])
        await checker.waitUntilIdle()
        #expect(checker.result(for: 2) == .unchecked)
    }

    @Test func whatAccessibilitySeesReplacesAnEarlierAnswer() async {
        let checker = make(Calls())
        checker.update(alive: [2: 42], toCheck: [helper(2)])
        await checker.waitUntilIdle()
        #expect(checker.result(for: 2) == .notAWindow)
        checker.update(alive: [2: 42], seen: [2: "AXStandardWindow"], toCheck: [])
        #expect(checker.result(for: 2) == .found(subrole: "AXStandardWindow"))
    }

    @Test func forgetsClosedWindowsSoAReusedNumberIsCheckedAgain() async {
        let calls = Calls()
        let checker = make(calls)
        checker.update(alive: [2: 42], toCheck: [helper(2)])
        await checker.waitUntilIdle()
        checker.update(alive: [:], toCheck: [])
        #expect(checker.result(for: 2) == .unchecked)
        checker.update(alive: [2: 42], toCheck: [helper(2)])
        await checker.waitUntilIdle()
        #expect(calls.all == [2, 2])
    }

    @Test func dropsTheAnswerWhenTheNumberWentToAnotherAppDuringTheCheck() async {
        let checker = make(Calls())
        checker.update(alive: [2: 42], toCheck: [helper(2)])
        checker.update(alive: [2: 77], toCheck: [])  // window 2 closed, and another app's window got its number
        await checker.waitUntilIdle()
        #expect(checker.result(for: 2) == .unchecked)
    }

    @Test func skipsQueuedWindowsThatCloseBeforeTheirTurn() async {
        let calls = Calls()
        let checker = make(calls)
        checker.update(alive: [1: 42, 2: 42], toCheck: [helper(1), helper(2)])
        checker.update(alive: [1: 42], toCheck: [])
        await checker.waitUntilIdle()
        #expect(calls.all == [1])
    }
}
