import AppKit
import ApplicationServices

/// Reports every window that gets focus, in any app: switching apps (Dock, clicks) and switching
/// windows inside one app (clicks, Cmd+`). Feeds the most-recently-used order.
final class FocusTracker {
    private let onFocus: (CGWindowID) -> Void
    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []

    init(onFocus: @escaping (CGWindowID) -> Void) {
        self.onFocus = onFocus
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let pid = Self.pid(in: note)
                MainActor.assumeIsolated { self?.appActivated(pid) }
            },
            center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let pid = Self.pid(in: note)
                MainActor.assumeIsolated { self?.watch(pid) }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let pid = Self.pid(in: note)
                MainActor.assumeIsolated { self?.unwatch(pid) }
            },
        ]
        for app in NSWorkspace.shared.runningApplications {
            watch(app.processIdentifier)
        }
    }

    /// The focused window of the app in front, if Accessibility can tell.
    static func frontmostWindowID() -> CGWindowID? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return focusedWindowID(of: pid)
    }

    nonisolated private static func pid(in note: Notification) -> pid_t? {
        (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
    }

    private func appActivated(_ pid: pid_t?) {
        guard let pid, let id = Self.focusedWindowID(of: pid) else { return }
        onFocus(id)
    }

    fileprivate func focusChanged(to window: AXUIElement) {
        if let id = SkyLight.windowID(of: window) {
            onFocus(id)
        }
    }

    private func watch(_ pid: pid_t?) {
        guard let pid, observers[pid] == nil,
              NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
        else { return }
        var observer: AXObserver?
        guard AXObserverCreate(pid, focusCallback, &observer) == .success, let observer else { return }
        let element = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard AXObserverAddNotification(observer, element, kAXFocusedWindowChangedNotification as CFString, context) == .success
        else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func unwatch(_ pid: pid_t?) {
        guard let pid else { return }
        AppIcons.forget(pid)
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    private static func focusedWindowID(of pid: pid_t) -> CGWindowID? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return SkyLight.windowID(of: value as! AXUIElement)
    }
}

/// Called on the main run loop, where the observers are scheduled.
nonisolated private func focusCallback(
    observer: AXObserver, element: AXUIElement, notification: CFString, context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    // The observers are scheduled on the main run loop, so this always runs on the main thread.
    nonisolated(unsafe) let window = element
    nonisolated(unsafe) let tracker = context
    MainActor.assumeIsolated {
        Unmanaged<FocusTracker>.fromOpaque(tracker).takeUnretainedValue().focusChanged(to: window)
    }
}
