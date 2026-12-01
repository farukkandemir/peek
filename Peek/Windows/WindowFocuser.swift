import AppKit
import ApplicationServices

protocol WindowFocusing {
    func focus(_ window: WindowInfo)
    /// Brings an app forward (its own front window), if it is still running.
    func focusApp(_ pid: pid_t)
    /// The window that has focus in the app in front, if Accessibility can tell.
    func frontmostWindowID() -> CGWindowID?
}

/// The steps that bring one window forward, worked out from its state so the order can be tested.
nonisolated enum FocusStep: Equatable {
    case unhideApp
    case unminimize
    /// The private window-server call (fronts the app and the exact window); if that is missing
    /// or fails, the public fallback that makes the app frontmost. On macOS 26.6 this alone doesn't
    /// switch desktops: the raise that follows does.
    case bringToFront
    case raise

    struct Situation {
        var isAppHidden: Bool
        var isMinimized: Bool
        /// False when the window's Accessibility element couldn't be found (app not answering).
        var hasAccessibilityElement: Bool
    }

    /// A minimized window Accessibility can't reach can't be un-minimized; it is still brought to front,
    /// which brings its app forward.
    static func plan(for situation: Situation) -> [FocusStep] {
        var steps: [FocusStep] = []
        if situation.isAppHidden { steps.append(.unhideApp) }
        if situation.isMinimized && situation.hasAccessibilityElement { steps.append(.unminimize) }
        steps.append(.bringToFront)
        if situation.hasAccessibilityElement { steps.append(.raise) }
        return steps
    }
}

/// Brings a window forward wherever it is: this desktop, another desktop, minimized, or in a hidden app.
/// The work runs on its own serial queue: a window still animating out of the Dock can make the raise
/// wait ~0.4 s, and on the main thread that froze the switcher panel on screen during the desktop switch.
struct SystemWindowFocuser: WindowFocusing {
    private static let queue = DispatchQueue(label: "Peek focus", qos: .userInteractive)

    func focus(_ window: WindowInfo) {
        Self.queue.async { Self.bringForward(window) }
    }

    func focusApp(_ pid: pid_t) {
        Self.queue.async {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
            if app.isHidden { app.unhide() }
            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.25)
            Self.makeFrontmost(axApp)
        }
    }

    func frontmostWindowID() -> CGWindowID? {
        FocusTracker.frontmostWindowID()
    }

    nonisolated private static func bringForward(_ window: WindowInfo) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        let axApp = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        // Windows on other desktops aren't in the app's list; find them directly, so raising them
        // makes macOS switch to their desktop. Skip the search if the app didn't answer (frozen).
        let listed = windows(of: axApp)
        let element = listed?.first { SkyLight.windowID(of: $0) == window.id }
            ?? (listed == nil ? nil : SkyLight.accessibilityElement(pid: window.pid, windowID: window.id))
        if let element { AXUIElementSetMessagingTimeout(element, 0.25) }

        let situation = FocusStep.Situation(
            isAppHidden: app?.isHidden ?? false,
            isMinimized: window.location == .minimized,
            hasAccessibilityElement: element != nil
        )

        for step in FocusStep.plan(for: situation) {
            switch step {
            case .unhideApp:
                app?.unhide()
            case .unminimize:
                if let element { AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
            case .bringToFront:
                if !WindowServerFocus.bringToFront(pid: window.pid, windowID: window.id) {
                    makeFrontmost(axApp)
                }
            case .raise:
                if let element {
                    AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
                    AXUIElementPerformAction(element, kAXRaiseAction as CFString)
                }
            }
        }
    }

    /// Peek is never the active app, so NSRunningApplication.activate() may be refused (macOS 14+);
    /// asking through Accessibility works from the background.
    nonisolated private static func makeFrontmost(_ axApp: AXUIElement) {
        AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// Nil when the app didn't answer.
    nonisolated private static func windows(of app: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return nil }
        return value as? [AXUIElement] ?? []
    }
}

#if DEBUG
/// Remembers what it was asked to focus; used with the fake window list.
final class FakeWindowFocuser: WindowFocusing {
    private(set) var focused: [CGWindowID] = []
    private(set) var focusedApps: [pid_t] = []
    var frontmost: CGWindowID?
    /// False imitates a slow switch: macOS still reports the old front window afterwards.
    private let switchesInstantly: Bool

    /// Starts as if the first fake window (101) is in front.
    init(frontmost: CGWindowID? = 101, switchesInstantly: Bool = true) {
        self.frontmost = frontmost
        self.switchesInstantly = switchesInstantly
    }

    func focus(_ window: WindowInfo) {
        focused.append(window.id)
        if switchesInstantly { frontmost = window.id }
    }

    func focusApp(_ pid: pid_t) {
        focusedApps.append(pid)
    }

    func frontmostWindowID() -> CGWindowID? {
        frontmost
    }
}
#endif

enum WindowFocuserFactory {
    static func make(defaults: UserDefaults = .standard) -> WindowFocusing {
        #if DEBUG
        if defaults.bool(forKey: "PeekFakeWindowList") {
            return FakeWindowFocuser()
        }
        #endif
        return SystemWindowFocuser()
    }
}
