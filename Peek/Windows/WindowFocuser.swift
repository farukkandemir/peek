import AppKit
import ApplicationServices

protocol WindowFocusing {
    func focus(_ window: WindowInfo)
    /// The window that has focus in the app in front, if Accessibility can tell.
    func frontmostWindowID() -> CGWindowID?
}

/// Brings a window forward through Accessibility. Basic version: windows on this desktop.
/// Other desktops and minimized windows come in build step 5.
struct SystemWindowFocuser: WindowFocusing {
    func focus(_ window: WindowInfo) {
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        if let element = Self.windows(of: app).first(where: { SkyLight.windowID(of: $0) == window.id }) {
            AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        }
        // Peek is never the active app, so NSRunningApplication.activate() may be refused (macOS 14+);
        // asking through Accessibility works from the background.
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    func frontmostWindowID() -> CGWindowID? {
        FocusTracker.frontmostWindowID()
    }

    private static func windows(of app: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }
}

#if DEBUG
/// Remembers what it was asked to focus; used with the fake window list.
final class FakeWindowFocuser: WindowFocusing {
    private(set) var focused: [CGWindowID] = []
    var frontmost: CGWindowID?

    /// Starts as if the first fake window (101) is in front.
    init(frontmost: CGWindowID? = 101) {
        self.frontmost = frontmost
    }

    func focus(_ window: WindowInfo) {
        focused.append(window.id)
        frontmost = window.id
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
