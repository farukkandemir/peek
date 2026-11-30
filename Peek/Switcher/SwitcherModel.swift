import CoreGraphics
import Observation

/// What the switcher panel shows: the windows in order and which one is highlighted.
@Observable
final class SwitcherModel {
    private(set) var windows: [WindowInfo] = []
    private(set) var selectedIndex = 0

    var selectedWindow: WindowInfo? {
        windows.indices.contains(selectedIndex) ? windows[selectedIndex] : nil
    }

    /// Like Windows: forwards starts on the window after the current one, so a quick tap flips between
    /// the last two; backwards starts on the last one. If the first window isn't the one in front
    /// (e.g. the front app has no window open), it is the one to go to.
    func start(with windows: [WindowInfo], backwards: Bool, currentWindowID: CGWindowID?) {
        self.windows = windows
        if windows.isEmpty {
            selectedIndex = 0
        } else if backwards {
            selectedIndex = windows.count - 1
        } else {
            let firstIsCurrent = currentWindowID != nil && windows[0].id == currentWindowID
            selectedIndex = firstIsCurrent ? min(1, windows.count - 1) : 0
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

    func clear() {
        windows = []
        selectedIndex = 0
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
