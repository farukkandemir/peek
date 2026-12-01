import AppKit
import ApplicationServices
import OSLog

/// Watches which Dock icon the mouse is on, through the Dock's Accessibility tree (DockDoor's technique):
/// the Dock marks the icon under the mouse as its list's "selected" child and announces each change.
/// The Dock is restarted now and then (`killall Dock`, settings changes), so Peek checks every
/// 2 s that it is still connected to the running Dock, and reconnects if not.
final class DockWatcher {
    static let dockBundleID = "com.apple.dock"
    static let reconnectInterval: Duration = .seconds(2)

    /// The hover, and the hovered icon's frame in Accessibility coordinates.
    private let onChange: (DockHover?, CGRect?) -> Void
    private var connection: (pid: pid_t, observer: AXObserver, list: AXUIElement)?
    private var changes = DockHoverChanges()
    private var reconnectTask: Task<Void, Never>?
    private var workspaceObservers: [NSObjectProtocol] = []
    /// Every call into the Dock waits at most this long, so a hung Dock can't freeze Peek.
    private static let timeout: Float = 0.25

    init(onChange: @escaping (DockHover?, CGRect?) -> Void) {
        self.onChange = onChange
    }

    func start() {
        guard reconnectTask == nil else { return }
        // An app launching or quitting under the mouse changes the hover's pid without the Dock
        // announcing anything, so look again.
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.selectionChanged() }
            }
        }
        reconnectTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.connectIfNeeded()
                try? await Task.sleep(for: Self.reconnectInterval)
            }
        }
    }

    /// The Dock's process and its icon list's frame in Accessibility coordinates. While an auto-hiding
    /// Dock is hidden or sliding, the frame is below (or beside) the screen; its size stays right.
    func dockList() -> (pid: pid_t, frame: CGRect)? {
        guard let connection, let frame = Self.frame(of: connection.list) else { return nil }
        return (connection.pid, frame)
    }

    private func connectIfNeeded() {
        let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: Self.dockBundleID).first?.processIdentifier
        let listAnswers = connection.map { Self.role(of: $0.list) == kAXListRole } ?? false
        switch DockReconnect.decide(connectedPID: connection?.pid, listAnswers: listAnswers, runningDockPID: dockPID) {
        case .keep:
            break
        case .reconnect:
            disconnect()
            if let dockPID { connect(to: dockPID) }
        case .disconnect:
            disconnect()
        }
    }

    private func connect(to pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.timeout)
        // Right after a restart the Dock may not have built its list yet; the next check retries.
        guard let list = Self.children(of: app).first(where: { Self.role(of: $0) == kAXListRole }) else { return }
        AXUIElementSetMessagingTimeout(list, Self.timeout)
        var observer: AXObserver?
        guard AXObserverCreate(pid, dockCallback, &observer) == .success, let observer else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard AXObserverAddNotification(observer, list, kAXSelectedChildrenChangedNotification as CFString, context) == .success
        else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        connection = (pid, observer, list)
        Logger.dock.info("Connected to the Dock (pid \(pid))")
    }

    private func disconnect() {
        guard let connection else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(connection.observer), .defaultMode)
        self.connection = nil
        report(nil)
        Logger.dock.info("Disconnected from the Dock (pid \(connection.pid))")
    }

    fileprivate func selectionChanged() {
        guard let list = connection?.list else { return }
        var value: CFTypeRef?
        let item = AXUIElementCopyAttributeValue(list, kAXSelectedChildrenAttribute as CFString, &value) == .success
            ? (value as? [AXUIElement])?.first : nil
        let running = NSWorkspace.shared.runningApplications.map {
            RunningAppFacts(pid: $0.processIdentifier, bundleURL: $0.bundleURL)
        }
        let facts = item.map(Self.facts)
        report(DockHover.from(facts, running: running), frame: facts?.frame)
    }

    /// Only changes are reported; the frame alone changing (Dock magnification) doesn't count.
    private func report(_ hover: DockHover?, frame: CGRect? = nil) {
        guard changes.update(hover) else { return }
        onChange(hover, frame)
    }

    private static func facts(_ item: AXUIElement) -> DockItemFacts {
        AXUIElementSetMessagingTimeout(item, timeout)
        return DockItemFacts(
            subrole: string(item, kAXSubroleAttribute),
            title: string(item, kAXTitleAttribute),
            url: attribute(item, kAXURLAttribute) as? URL,
            frame: frame(of: item)
        )
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = attribute(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let sizeValue = attribute(element, kAXSizeAttribute), CFGetTypeID(sizeValue) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func role(of element: AXUIElement) -> String? {
        string(element, kAXRoleAttribute)
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}

extension Logger {
    static let dock = Logger(subsystem: "com.farukkandemir.Peek", category: "dock")
}

/// Called on the main run loop, where the observer is scheduled.
nonisolated private func dockCallback(
    observer: AXObserver, element: AXUIElement, notification: CFString, context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    nonisolated(unsafe) let watcher = context
    MainActor.assumeIsolated {
        Unmanaged<DockWatcher>.fromOpaque(watcher).takeUnretainedValue().selectionChanged()
    }
}
