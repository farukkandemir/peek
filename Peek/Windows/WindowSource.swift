import AppKit
import ApplicationServices

protocol WindowSource {
    func snapshot() -> WindowListSnapshot
    /// Every window that exists right now, of any kind. Cheap: no Accessibility, no desktops.
    func existingWindowIDs() -> Set<CGWindowID>
}

struct SystemWindowSource: WindowSource {
    var checker = OtherDesktopWindowChecker()

    func snapshot() -> WindowListSnapshot {
        let desktops = DesktopParser.desktops(from: SkyLight.managedDisplaySpaces())
        let regularPIDs = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .map(\.processIdentifier)
        )
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let (facts, answeringPIDs) = accessibilityFacts(for: regularPIDs)
        let infoList = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []

        let raw = infoList.compactMap { info -> RawWindow? in
            guard let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
            else { return nil }
            let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let isRegularApp = regularPIDs.contains(pid)
            let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
                .flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
            return RawWindow(
                id: id,
                pid: pid,
                appName: info[kCGWindowOwnerName as String] as? String ?? "",
                windowServerTitle: info[kCGWindowName as String] as? String,
                layer: layer,
                alpha: (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1,
                size: bounds.size,
                // Only ask for desktops where it matters; the full list has hundreds of entries.
                spaceIDs: isRegularApp && layer == 0 ? SkyLight.spaceIDs(for: id) : [],
                isRegularApp: isRegularApp,
                isOwnApp: pid == ownPID,
                isAccessibilityAvailable: answeringPIDs.contains(pid),
                accessibility: facts[id],
                otherDesktopCheck: checker.result(for: id)
            )
        }
        let currentSpaceIDs = Set(desktops.filter(\.isCurrent).map(\.id))
        checker.update(
            alive: Dictionary(raw.map { ($0.id, $0.pid) }, uniquingKeysWith: { first, _ in first }),
            seen: facts.mapValues(\.subrole),
            toCheck: raw.filter { WindowListBuilder.needsOtherDesktopCheck($0, currentSpaceIDs: currentSpaceIDs) }
                .map { .init(pid: $0.pid, id: $0.id, hasTitle: !($0.windowServerTitle ?? "").isEmpty) }
        )
        return WindowListBuilder.build(raw: raw, desktops: desktops)
    }

    func existingWindowIDs() -> Set<CGWindowID> {
        let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(list.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value })
    }

    /// Accessibility lists an app's windows on the current desktop plus its minimized ones.
    /// Also returns which apps answered, so a frozen app's windows aren't mistaken for junk.
    private func accessibilityFacts(for pids: Set<pid_t>) -> ([CGWindowID: AccessibilityFacts], Set<pid_t>) {
        var facts: [CGWindowID: AccessibilityFacts] = [:]
        var answering: Set<pid_t> = []
        for pid in pids {
            let app = AXUIElementCreateApplication(pid)
            // A frozen app would otherwise block Peek for the default 6 seconds.
            AXUIElementSetMessagingTimeout(app, 0.25)
            guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            answering.insert(pid)
            for window in windows {
                AXUIElementSetMessagingTimeout(window, 0.25)
                guard let id = SkyLight.windowID(of: window) else { continue }
                facts[id] = AccessibilityFacts(
                    title: attribute(window, kAXTitleAttribute) as? String,
                    subrole: attribute(window, kAXSubroleAttribute) as? String,
                    isMinimized: attribute(window, kAXMinimizedAttribute) as? Bool ?? false
                )
            }
        }
        return (facts, answering)
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}

#if DEBUG
/// Fixed windows for UI tests, selected with the `-PeekFakeWindowList YES` launch argument.
/// It runs through the real filter, so tests cover that too.
struct FakeWindowSource: WindowSource {
    static let desktops = [
        Desktop(id: 1, label: "Desktop 1", isCurrent: true),
        Desktop(id: 2, label: "Desktop 2", isCurrent: false),
        Desktop(id: 3, label: "Full Screen", isCurrent: false, isFullscreen: true),
    ]

    static let raw: [RawWindow] = [
        window(101, "Safari", title: "Apple", spaces: [1], minimized: false),
        window(102, "Notes", title: "Shopping list", spaces: [2], seenByAccessibility: false),
        window(103, "TextEdit", title: "Draft", spaces: [], minimized: true),
        window(104, "Keynote", title: "Talk", spaces: [3], seenByAccessibility: false),
        {
            var helper = window(201, "Control Center", title: "", spaces: [1], minimized: false)
            helper.isRegularApp = false
            return helper
        }(),
    ]

    /// Extra windows on Desktop 1 (ids 301, 302, …), for testing a switcher too full for the screen.
    var extraWindows = 0

    private var allRaw: [RawWindow] {
        Self.raw + (0..<extraWindows).map { Self.window(CGWindowID(301 + $0), "Finder", title: "Folder \($0 + 1)", spaces: [1]) }
    }

    func snapshot() -> WindowListSnapshot {
        WindowListBuilder.build(raw: allRaw, desktops: Self.desktops)
    }

    func existingWindowIDs() -> Set<CGWindowID> {
        Set(allRaw.map(\.id))
    }

    private static func window(
        _ id: CGWindowID, _ app: String, title: String, spaces: [CGSSpaceID],
        minimized: Bool = false, seenByAccessibility: Bool = true
    ) -> RawWindow {
        RawWindow(
            id: id, pid: pid_t(id), appName: app, windowServerTitle: title, layer: 0, alpha: 1,
            size: CGSize(width: 800, height: 600), spaceIDs: spaces, isRegularApp: true, isOwnApp: false,
            isAccessibilityAvailable: true,
            accessibility: seenByAccessibility
                ? AccessibilityFacts(title: title, subrole: "AXStandardWindow", isMinimized: minimized)
                : nil
        )
    }
}
#endif

enum WindowSourceFactory {
    static func make(defaults: UserDefaults = .standard) -> WindowSource {
        #if DEBUG
        if Showcase.isOn(defaults) {
            return ShowcaseWindowSource()
        }
        if defaults.bool(forKey: "PeekFakeWindowList") {
            return FakeWindowSource(extraWindows: defaults.integer(forKey: "PeekFakeExtraWindows"))
        }
        #endif
        return SystemWindowSource()
    }
}
