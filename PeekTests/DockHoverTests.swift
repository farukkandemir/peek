import Foundation
import Testing
@testable import Peek

@MainActor
struct DockHoverTests {
    private let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app/")
    private let running = [
        RunningAppFacts(pid: 42, bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app")),
        RunningAppFacts(pid: 7, bundleURL: nil),
    ]

    @Test func anAppIconOfARunningAppGivesItsProcess() {
        let item = DockItemFacts(subrole: "AXApplicationDockItem", title: "Google Chrome", url: chrome)
        #expect(DockHover.from(item, running: running) == .app(name: "Google Chrome", pid: 42))
    }

    @Test func anAppThatIsNotRunningHasNoProcess() {
        let item = DockItemFacts(subrole: "AXApplicationDockItem", title: "TV", url: URL(fileURLWithPath: "/System/Applications/TV.app/"))
        #expect(DockHover.from(item, running: running) == .app(name: "TV", pid: nil))
    }

    @Test func anAppIconWithoutAURLHasNoProcess() {
        let item = DockItemFacts(subrole: "AXApplicationDockItem", title: "Odd", url: nil)
        #expect(DockHover.from(item, running: running) == .app(name: "Odd", pid: nil))
    }

    @Test func trashFoldersAndSeparatorsAreNotApps() {
        let trash = DockItemFacts(subrole: "AXTrashDockItem", title: "Trash", url: nil)
        let separator = DockItemFacts(subrole: "AXSeparatorDockItem", title: nil, url: nil)
        #expect(DockHover.from(trash, running: running) == .other(title: "Trash"))
        #expect(DockHover.from(separator, running: running) == .other(title: ""))
    }

    @Test func nothingUnderTheMouseIsNoHover() {
        #expect(DockHover.from(nil, running: running) == nil)
    }

    @Test func reportsOnlyChanges() {
        var changes = DockHoverChanges()
        let results = [nil, .app(name: "A", pid: 1), .app(name: "A", pid: 1), .app(name: "B", pid: 2), nil]
            .map { (hover: DockHover?) in changes.update(hover) }
        #expect(results == [false, true, false, true, true])
        #expect(changes.current == nil)
    }

    @Test func anAppIconWithoutATitleHasAnEmptyName() {
        let item = DockItemFacts(subrole: "AXApplicationDockItem", title: nil, url: chrome)
        #expect(DockHover.from(item, running: running) == .app(name: "", pid: 42))
    }

    @Test func aURLAloneDoesNotMakeAnItemAnApp() {
        let folder = DockItemFacts(subrole: "AXFolderDockItem", title: "Downloads", url: URL(fileURLWithPath: "/Users/me/Downloads/"))
        #expect(DockHover.from(folder, running: running) == .other(title: "Downloads"))
    }

    @Test func twoRunningCopiesOfAnAppPickTheFirst() {
        let copies = [RunningAppFacts(pid: 1, bundleURL: chrome), RunningAppFacts(pid: 2, bundleURL: chrome)]
        let item = DockItemFacts(subrole: "AXApplicationDockItem", title: "Google Chrome", url: chrome)
        #expect(DockHover.from(item, running: copies) == .app(name: "Google Chrome", pid: 1))
    }

    @Test func afterADisconnectTheSameIconIsReportedAgain() {
        var changes = DockHoverChanges()
        let chrome = DockHover.app(name: "Chrome", pid: 1)
        let results = [chrome, nil, nil, chrome].map { (hover: DockHover?) in changes.update(hover) }
        // Disconnecting reports "nothing under the mouse" once; reconnecting reports the icon again.
        #expect(results == [true, true, false, true])
    }
}

@MainActor
struct DockReconnectTests {
    @Test func keepsAWorkingConnectionToTheRunningDock() {
        #expect(DockReconnect.decide(connectedPID: 5, listAnswers: true, runningDockPID: 5) == .keep)
    }

    @Test func reconnectsAfterTheDockRestarts() {
        #expect(DockReconnect.decide(connectedPID: 5, listAnswers: true, runningDockPID: 9) == .reconnect)
    }

    @Test func reconnectsWhenTheDockRebuiltItsList() {
        #expect(DockReconnect.decide(connectedPID: 5, listAnswers: false, runningDockPID: 5) == .reconnect)
    }

    @Test func connectsWhenNotConnectedYet() {
        #expect(DockReconnect.decide(connectedPID: nil, listAnswers: false, runningDockPID: 5) == .reconnect)
    }

    @Test func disconnectsWhileTheDockIsGoneAndWaits() {
        #expect(DockReconnect.decide(connectedPID: 5, listAnswers: false, runningDockPID: nil) == .disconnect)
        #expect(DockReconnect.decide(connectedPID: nil, listAnswers: false, runningDockPID: nil) == .keep)
    }
}
