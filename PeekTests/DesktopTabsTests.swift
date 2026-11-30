import CoreGraphics
import Testing
@testable import Peek

@MainActor
struct DesktopMemoryTests {
    private func window(_ id: CGWindowID, _ location: WindowInfo.Location) -> WindowInfo {
        WindowInfo(id: id, pid: 1, appName: "App", title: "", location: location)
    }

    @Test func keepsWindowsOnTheCurrentDesktopInOrder() {
        let memory = DesktopMemory()
        let windows = [window(1, .desktops([2])), window(2, .desktops([1])), window(3, .desktops([1]))]
        #expect(memory.onThisDesktop(windows, current: [1]).map(\.id) == [2, 3])
    }

    @Test func aWindowOnAllDesktopsIsOnThisOne() {
        let memory = DesktopMemory()
        #expect(memory.onThisDesktop([window(1, .desktops([1, 2, 3]))], current: [2]).map(\.id) == [1])
    }

    @Test func aMinimizedWindowBelongsToTheDesktopItCameFrom() {
        var memory = DesktopMemory()
        memory.note([window(1, .desktops([2])), window(2, .desktops([1]))])
        let minimized = [window(1, .minimized), window(2, .minimized)]
        #expect(memory.onThisDesktop(minimized, current: [1]).map(\.id) == [2])
        #expect(memory.onThisDesktop(minimized, current: [2]).map(\.id) == [1])
    }

    @Test func aMinimizedWindowPeekNeverSawOnADesktopShowsHere() {
        let memory = DesktopMemory()
        #expect(memory.onThisDesktop([window(1, .minimized)], current: [5]).map(\.id) == [1])
    }

    @Test func noticingAMinimizedWindowKeepsItsOldDesktop() {
        var memory = DesktopMemory()
        memory.note([window(1, .desktops([2]))])
        memory.note([window(1, .minimized)])
        #expect(memory.onThisDesktop([window(1, .minimized)], current: [1]).isEmpty)
    }

    @Test func forgetsClosedWindowsSoAReusedIDStartsFresh() {
        var memory = DesktopMemory()
        memory.note([window(1, .desktops([2]))])
        memory.note([])
        #expect(memory.lastSeen.isEmpty)
    }

    @Test func aWindowWithNoReportedDesktopGoesByWhereItWasLastSeen() {
        var memory = DesktopMemory()
        #expect(memory.onThisDesktop([window(1, .unknown)], current: [1]).map(\.id) == [1])
        memory.note(1, on: [2])
        #expect(memory.onThisDesktop([window(1, .unknown)], current: [1]).isEmpty)
        #expect(memory.onThisDesktop([window(1, .unknown)], current: [2]).map(\.id) == [1])
    }

    @Test func notingAWindowWithNoDesktopsKeepsTheOldOne() {
        var memory = DesktopMemory()
        memory.note(1, on: [2])
        memory.note(1, on: [])
        #expect(memory.lastSeen[1] == [2])
    }

    @Test func tabsFlipToEachOther() {
        #expect(DesktopTab.thisDesktop.other == .allDesktops)
        #expect(DesktopTab.allDesktops.other == .thisDesktop)
    }
}
