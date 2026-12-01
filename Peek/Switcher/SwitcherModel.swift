import CoreGraphics
import Observation

/// What the switcher panel shows: the open tab, its windows in order, and which one is highlighted.
@Observable
final class SwitcherModel {
    private(set) var tab: DesktopTab = .thisDesktop
    private(set) var selectedIndex = 0
    private var allWindows: [WindowInfo] = []
    private var thisDesktopWindows: [WindowInfo] = []
    private var currentWindowID: CGWindowID?

    /// Every window in the session, on both tabs.
    var allWindowIDs: Set<CGWindowID> { Set(allWindows.map(\.id)) }

    var windows: [WindowInfo] {
        tab == .thisDesktop ? thisDesktopWindows : allWindows
    }

    var selectedWindow: WindowInfo? {
        windows.indices.contains(selectedIndex) ? windows[selectedIndex] : nil
    }

    /// Where a quick tap-and-release goes (the panel never showed): picked from every desktop,
    /// so a quick tap flips back to the last window even when it is on another desktop.
    private(set) var quickSwitchWindow: WindowInfo?

    /// Opens on This Desktop. `thisDesktop` is the part of `windows` on the current desktop, same order.
    /// Like Windows: forwards starts on the window after the current one, so a quick tap flips between
    /// the last two; backwards starts on the last one. If the first window isn't the one in front
    /// (e.g. the front app has no window open), it is the one to go to.
    func start(with windows: [WindowInfo], thisDesktop: [WindowInfo], backwards: Bool, currentWindowID: CGWindowID?) {
        allWindows = windows
        thisDesktopWindows = thisDesktop
        self.currentWindowID = currentWindowID
        tab = .thisDesktop
        selectedIndex = Self.startIndex(in: thisDesktop, backwards: backwards, currentWindowID: currentWindowID)
        quickSwitchWindow = windows.isEmpty
            ? nil : windows[Self.startIndex(in: windows, backwards: backwards, currentWindowID: currentWindowID)]
    }

    /// Keeps the highlighted window if the new tab has it; otherwise starts over as on open.
    func show(_ tab: DesktopTab) {
        guard tab != self.tab else { return }
        let kept = selectedWindow?.id
        self.tab = tab
        if let kept, let index = windows.firstIndex(where: { $0.id == kept }) {
            selectedIndex = index
        } else {
            selectedIndex = Self.startIndex(in: windows, backwards: false, currentWindowID: currentWindowID)
        }
    }

    func moveNext() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % windows.count
    }

    func movePrevious() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + windows.count) % windows.count
    }

    /// Drops windows that closed while the switcher is open. The highlight stays on the same window,
    /// or, if that one closed, on the window that took its place.
    func remove(_ closed: Set<CGWindowID>) {
        guard !closed.isEmpty else { return }
        // Windows staying before the highlight: the highlighted window's new place, or, if it closed,
        // the place of the window after it.
        let staying = windows.prefix(selectedIndex).filter { !closed.contains($0.id) }.count
        allWindows.removeAll { closed.contains($0.id) }
        thisDesktopWindows.removeAll { closed.contains($0.id) }
        if let quick = quickSwitchWindow, closed.contains(quick.id) { quickSwitchWindow = nil }
        selectedIndex = min(staying, max(0, windows.count - 1))
    }

    func clear() {
        allWindows = []
        thisDesktopWindows = []
        currentWindowID = nil
        quickSwitchWindow = nil
        tab = .thisDesktop
        selectedIndex = 0
    }

    private static func startIndex(in windows: [WindowInfo], backwards: Bool, currentWindowID: CGWindowID?) -> Int {
        if windows.isEmpty { return 0 }
        if backwards { return windows.count - 1 }
        let firstIsCurrent = currentWindowID != nil && windows[0].id == currentWindowID
        return firstIsCurrent ? min(1, windows.count - 1) : 0
    }
}

/// Most-recently-used window order, newest first.
struct RecentWindows {
    private(set) var ids: [CGWindowID] = []

    mutating func noteFocused(_ id: CGWindowID) {
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
    }

    /// Windows seen focused come first, newest first; the rest keep macOS's front-to-back order.
    /// Also forgets windows that no longer exist.
    mutating func order(_ windows: [WindowInfo]) -> [WindowInfo] {
        let present = Set(windows.map(\.id))
        ids.removeAll { !present.contains($0) }
        let rank = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        let known = windows.filter { rank[$0.id] != nil }.sorted { rank[$0.id]! < rank[$1.id]! }
        return known + windows.filter { rank[$0.id] == nil }
    }
}
