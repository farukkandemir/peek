import CoreGraphics

/// The two tabs at the top of the switcher.
enum DesktopTab: CaseIterable {
    case thisDesktop
    case allDesktops

    var title: String {
        switch self {
        case .thisDesktop: "This Desktop"
        case .allDesktops: "All Desktops"
        }
    }

    var other: DesktopTab {
        self == .thisDesktop ? .allDesktops : .thisDesktop
    }
}

/// Remembers which desktops each window was last seen on, because macOS forgets that once a window
/// is minimized. A minimized window then belongs to the desktop it came from.
struct DesktopMemory {
    private(set) var lastSeen: [CGWindowID: [CGSSpaceID]] = [:]

    /// Records where each window is now and forgets windows that no longer exist.
    mutating func note(_ windows: [WindowInfo]) {
        let present = Set(windows.map(\.id))
        lastSeen = lastSeen.filter { present.contains($0.key) }
        for window in windows {
            if case .desktops(let ids) = window.location { note(window.id, on: ids) }
        }
    }

    /// Records one window's desktops, e.g. when it gets focus (a new window almost always does
    /// before it is minimized). An empty list (minimized, or not known) keeps what was seen before.
    mutating func note(_ id: CGWindowID, on desktops: [CGSSpaceID]) {
        if !desktops.isEmpty { lastSeen[id] = desktops }
    }

    /// The windows that belong on the desktop being shown. A minimized window, or one whose desktop
    /// macOS doesn't report, goes by where Peek last saw it; if Peek never saw it on a desktop
    /// (e.g. minimized before Peek started), it counts as this desktop's.
    func onThisDesktop(_ windows: [WindowInfo], current: Set<CGSSpaceID>) -> [WindowInfo] {
        windows.filter { window in
            switch window.location {
            case .desktops(let ids):
                return !current.isDisjoint(with: ids)
            case .minimized, .unknown:
                guard let ids = lastSeen[window.id] else { return true }
                return !current.isDisjoint(with: ids)
            }
        }
    }
}
