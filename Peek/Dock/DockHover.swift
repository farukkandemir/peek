import Foundation

/// What the Dock reports about the icon under the mouse, read through Accessibility.
struct DockItemFacts: Equatable {
    var subrole: String?
    var title: String?
    /// The app's bundle on disk, for app icons.
    var url: URL?
    /// Where the icon is on screen, in Accessibility coordinates (origin top-left of the main screen).
    var frame: CGRect?
}

/// An app running with the given bundle, as far as hover detection cares.
struct RunningAppFacts: Equatable {
    let pid: pid_t
    let bundleURL: URL?
}

/// What the mouse is resting on in the Dock.
enum DockHover: Equatable {
    /// An app icon. `pid` is nil when the app isn't running (no windows to preview).
    case app(name: String, pid: pid_t?)
    /// Something else: a folder, the Trash, a minimized window, a separator.
    case other(title: String)

    static let appSubrole = "AXApplicationDockItem"

    /// `item` is nil when nothing in the Dock is under the mouse.
    static func from(_ item: DockItemFacts?, running: [RunningAppFacts]) -> DockHover? {
        guard let item else { return nil }
        let title = item.title ?? ""
        guard item.subrole == appSubrole else { return .other(title: title) }
        let pid = item.url.flatMap { url in
            running.first { $0.bundleURL.map { Self.sameFile($0, url) } ?? false }?.pid
        }
        return .app(name: title, pid: pid)
    }

    /// The Dock's URL ends in a slash and the app's may not; comparing paths ignores that.
    /// (No symlink resolving: it touches the disk on every hover, and app bundles are real paths.)
    private static func sameFile(_ a: URL, _ b: URL) -> Bool {
        a.standardizedFileURL.path == b.standardizedFileURL.path
    }
}

/// Reports a hover only when it changes, so the same icon isn't reported again and again.
struct DockHoverChanges {
    private(set) var current: DockHover?

    /// Returns true when `hover` is different from the last one.
    mutating func update(_ hover: DockHover?) -> Bool {
        guard hover != current else { return false }
        current = hover
        return true
    }
}

/// What the 2 s check does about the Dock connection.
enum DockReconnect: Equatable {
    case keep
    case reconnect
    case disconnect

    /// `listAnswers` is false when the Dock list Peek watches no longer exists (the Dock rebuilt it).
    static func decide(connectedPID: pid_t?, listAnswers: Bool, runningDockPID: pid_t?) -> DockReconnect {
        guard let runningDockPID else { return connectedPID == nil ? .keep : .disconnect }
        return connectedPID == runningDockPID && listAnswers ? .keep : .reconnect
    }
}
