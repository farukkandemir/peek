import CoreGraphics
import Foundation

/// Everything macOS tells us about one window, before deciding whether it is a real window.
struct RawWindow: Equatable {
    var id: CGWindowID
    var pid: pid_t
    var appName: String
    var windowServerTitle: String?
    var layer: Int
    var alpha: Double
    var size: CGSize
    var spaceIDs: [CGSSpaceID]
    var isRegularApp: Bool
    var isOwnApp: Bool
    /// False when asking the app for its windows failed (frozen app, or no Accessibility permission).
    var isAccessibilityAvailable: Bool
    /// Nil when Accessibility does not list this window (it can't see windows on other desktops).
    var accessibility: AccessibilityFacts?
    /// For a window on another desktop: what looking it up directly found, once Peek has checked.
    var otherDesktopCheck: OtherDesktopCheck = .unchecked
}

/// What looking up a window on another desktop through Accessibility found. The app's window list only
/// covers the current desktop, so these windows are looked up one by one, in the background.
nonisolated enum OtherDesktopCheck: Equatable, Sendable {
    case unchecked
    /// Accessibility knows the window: it is judged by its subrole like any other.
    case found(subrole: String?)
    /// Accessibility has no window by that number: a helper, like Chrome's hidden address-bar dropdown.
    case notAWindow
}

struct AccessibilityFacts: Equatable {
    var title: String?
    var subrole: String?
    var isMinimized: Bool
}

enum WindowFilter {
    static let minimumSide: CGFloat = 50
    /// Window types a person would switch to. Some real windows (e.g. Messages conversations) report AXDialog.
    static let windowSubroles: Set<String> = ["AXStandardWindow", "AXDialog"]

    enum Verdict: Equatable {
        case included
        case excluded(String)
    }

    /// macOS lists hundreds of invisible helper windows; this keeps the ones a person would call a window.
    static func verdict(for window: RawWindow, currentSpaceIDs: Set<CGSSpaceID>) -> Verdict {
        if window.isOwnApp { return .excluded("Peek's own window") }
        if !window.isRegularApp { return .excluded("app has no Dock icon") }
        if window.layer != 0 { return .excluded("not a normal window layer (\(window.layer))") }
        if window.alpha <= 0 { return .excluded("fully transparent") }
        if window.size.width < minimumSide || window.size.height < minimumSide {
            return .excluded("smaller than \(Int(minimumSide)) pt")
        }
        if let facts = window.accessibility {
            let subrole = facts.subrole ?? "none"
            return windowSubroles.contains(subrole) ? .included : .excluded("Accessibility subrole \(subrole)")
        }
        switch window.otherDesktopCheck {
        case .found(let subrole):
            let subrole = subrole ?? "none"
            return windowSubroles.contains(subrole)
                ? .included : .excluded("Accessibility subrole \(subrole) (checked on its desktop)")
        case .notAWindow:
            return .excluded("unknown to Accessibility (checked on its desktop)")
        case .unchecked:
            break
        }
        if window.spaceIDs.isEmpty {
            return .excluded(window.isAccessibilityAvailable
                ? "on no desktop and unknown to Accessibility"
                : "on no desktop; Accessibility unavailable")
        }
        // Accessibility sees every real window on the current desktop, so anything it misses there is a helper.
        // If Accessibility couldn't answer for this app, keep the window rather than hide a real one.
        if window.isAccessibilityAvailable, !currentSpaceIDs.isDisjoint(with: window.spaceIDs) {
            return .excluded("on this desktop but unknown to Accessibility")
        }
        return .included
    }
}

enum WindowListBuilder {
    /// Windows kept only because Accessibility couldn't see them (on another desktop) and that
    /// haven't been looked up yet. Apps that didn't answer Accessibility are left alone.
    static func needsOtherDesktopCheck(_ window: RawWindow, currentSpaceIDs: Set<CGSSpaceID>) -> Bool {
        window.accessibility == nil && window.otherDesktopCheck == .unchecked && window.isAccessibilityAvailable
            && WindowFilter.verdict(for: window, currentSpaceIDs: currentSpaceIDs) == .included
    }

    /// Keeps macOS's front-to-back order.
    static func build(raw: [RawWindow], desktops: [Desktop]) -> WindowListSnapshot {
        let currentSpaceIDs = Set(desktops.filter(\.isCurrent).map(\.id))
        var snapshot = WindowListSnapshot(desktops: desktops)
        for window in raw {
            let title = title(of: window)
            switch WindowFilter.verdict(for: window, currentSpaceIDs: currentSpaceIDs) {
            case .included:
                snapshot.windows.append(WindowInfo(
                    id: window.id, pid: window.pid, appName: window.appName,
                    title: title, location: location(of: window)
                ))
            case .excluded(let reason):
                snapshot.excluded.append(ExcludedWindow(
                    id: window.id, appName: window.appName, title: title, reason: reason
                ))
            }
        }
        return snapshot
    }

    private static func title(of window: RawWindow) -> String {
        if let title = window.accessibility?.title, !title.isEmpty { return title }
        return window.windowServerTitle ?? ""
    }

    private static func location(of window: RawWindow) -> WindowInfo.Location {
        if window.accessibility?.isMinimized == true { return .minimized }
        return window.spaceIDs.isEmpty ? .unknown : .desktops(window.spaceIDs)
    }
}

enum DesktopParser {
    private static let fullscreenSpaceType = 4

    /// Reads the private display-spaces list into numbered desktops, in the order Mission Control shows them.
    static func desktops(from displays: [[String: Any]]) -> [Desktop] {
        var desktops: [Desktop] = []
        var number = 0
        for display in displays {
            let current = (display["Current Space"] as? [String: Any]).flatMap(spaceID)
            for space in display["Spaces"] as? [[String: Any]] ?? [] {
                guard let id = spaceID(space) else { continue }
                let isFullscreen = (space["type"] as? NSNumber)?.intValue == fullscreenSpaceType
                let label: String
                if isFullscreen {
                    label = "Full Screen"
                } else {
                    number += 1
                    label = "Desktop \(number)"
                }
                desktops.append(Desktop(id: id, label: label, isCurrent: id == current, isFullscreen: isFullscreen))
            }
        }
        return desktops
    }

    private static func spaceID(_ space: [String: Any]) -> CGSSpaceID? {
        (space["ManagedSpaceID"] as? NSNumber)?.uint64Value
    }
}
