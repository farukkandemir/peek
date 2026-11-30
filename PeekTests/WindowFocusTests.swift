import ApplicationServices
import Foundation
import Testing
@testable import Peek

@MainActor
struct FocusStepTests {
    private func situation(hidden: Bool = false, minimized: Bool = false, element: Bool = true) -> FocusStep.Situation {
        FocusStep.Situation(isAppHidden: hidden, isMinimized: minimized, hasAccessibilityElement: element)
    }

    @Test func aWindowOnThisDesktopIsBroughtToFrontThenRaised() {
        #expect(FocusStep.plan(for: situation()) == [.bringToFront, .raise])
    }

    @Test func aWindowWithoutAnElementIsOnlyBroughtToFront() {
        // Happens only when the app doesn't answer Accessibility, so there is nothing to raise.
        #expect(FocusStep.plan(for: situation(element: false)) == [.bringToFront])
    }

    @Test func aMinimizedWindowIsUnminimizedFirst() {
        #expect(FocusStep.plan(for: situation(minimized: true)) == [.unminimize, .bringToFront, .raise])
    }

    @Test func aMinimizedWindowAccessibilityCannotReachIsStillBroughtToFront() {
        #expect(FocusStep.plan(for: situation(minimized: true, element: false)) == [.bringToFront])
    }

    @Test func aHiddenAppIsShownFirst() {
        #expect(FocusStep.plan(for: situation(hidden: true, minimized: true))
            == [.unhideApp, .unminimize, .bringToFront, .raise])
    }
}

@MainActor
struct WindowServerFocusTests {
    @Test func findsThePrivateCallsOnThisMacOSVersion() {
        // If this fails after a macOS update, switching falls back to the public way: check DECISIONS.md.
        #expect(WindowServerFocus.isAvailable)
    }
}

@MainActor
struct OtherDesktopLookupTests {
    @Test func stopsAtTheBudgetEvenWhenEveryTryIsSlow() {
        let start = ContinuousClock.now
        var tries = 0
        let element = SkyLight.firstElement(within: .milliseconds(60)) { _ in
            tries += 1
            Thread.sleep(forTimeInterval: 0.02)
            return nil
        }
        #expect(element == nil)
        #expect(tries <= 4)
        #expect(ContinuousClock.now - start < .milliseconds(150))
    }

    @Test func returnsTheFirstMatch() {
        let match = AXUIElementCreateApplication(1)
        var tried: [UInt64] = []
        let element = SkyLight.firstElement(within: .seconds(1)) { number in
            tried.append(number)
            return number == 3 ? match : nil
        }
        #expect(element.map { CFEqual($0, match) } == true)
        #expect(tried == [0, 1, 2, 3])
    }

    @Test func givesUpWithinItsTimeBudgetWhenTheWindowDoesNotExist() {
        let start = ContinuousClock.now
        let element = SkyLight.accessibilityElement(
            pid: ProcessInfo.processInfo.processIdentifier, windowID: 0xFFFF_FFF0, budget: .milliseconds(50)
        )
        #expect(element == nil)
        #expect(ContinuousClock.now - start < .milliseconds(500))
    }
}
