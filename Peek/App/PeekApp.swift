import OSLog
import SwiftUI

@main
struct PeekApp: App {
    @NSApplicationDelegateAdaptor private var services: AppServices
    @State private var permissions = PermissionsModel(service: PermissionServiceFactory.make())

    var body: some Scene {
        MenuBarExtra("Peek", systemImage: "rectangle.on.rectangle") {
            MenuBarMenu()
        }

        Window("Peek Preferences", id: PreferencesView.windowID) {
            PreferencesView(model: permissions)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(permissions.allGranted ? .suppressed : .presented)

        #if DEBUG
        Window("Window List (Debug)", id: WindowListDebugView.windowID) {
            WindowListDebugView(source: services.windowSource, thumbnails: services.thumbnails)
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        #endif
    }
}

/// Long-lived parts of Peek, created once at launch.
final class AppServices: NSObject, NSApplicationDelegate {
    /// The switcher stays on Option+Tab (decided 2026-11-30); Cmd+Tab is a "Later" item in DECISIONS.md.
    static let switcherTrigger: SwitcherKeys.Modifiers = .option

    let windowSource = WindowSourceFactory.make()
    let thumbnails = ThumbnailStore(capturer: ThumbnailCapturerFactory.make())
    private(set) lazy var switcher = SwitcherController(
        source: windowSource, thumbnails: thumbnails, focuser: WindowFocuserFactory.make()
    )
    private lazy var focusTracker = FocusTracker { [weak self] id in
        self?.switcher.noteFocused(id)
    }
    private(set) lazy var dockPreview: DockPreviewController = DockPreviewController(
        source: windowSource,
        thumbnails: ThumbnailStore(capturer: ThumbnailCapturerFactory.make()),
        focuser: WindowFocuserFactory.make(),
        order: { [weak self] windows in self?.switcher.recentOrder(windows) ?? windows },
        fallbackImage: { [weak self] id in self?.thumbnails.images[id] },
        dockList: { [weak self] in self?.dockWatcher.dockList() },
        mouseLocation: Self.previewMouseLocation()
    )
    private lazy var dockWatcher: DockWatcher = DockWatcher { [weak self] hover, frame in
        Logger.dock.info("Dock hover: \(hover.map { String(describing: $0) } ?? "nothing", privacy: .public)")
        self?.dockPreview.hoverChanged(hover, accessibilityFrame: frame)
    }
    private lazy var keyboard = KeyboardTap(trigger: Self.switcherTrigger) { [weak self] action in
        self?.switcher.handle(action)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = switcher
        #if DEBUG
        if showFakeDockHover() { return }
        #endif
        startWhenTrusted()
    }

    /// The real mouse; with a pretend Dock hover (UI tests), a mouse resting on the pretend icon.
    private static func previewMouseLocation() -> () -> CGPoint {
        #if DEBUG
        if let icon = fakeDockIcon {
            let height = NSScreen.screens.first?.frame.height ?? 0
            let appKit = DockPreviewPlacement.appKitFrame(fromAccessibility: icon, mainScreenHeight: height)
            return { CGPoint(x: appKit.midX, y: appKit.midY) }
        }
        #endif
        return { NSEvent.mouseLocation }
    }

    #if DEBUG
    /// A pretend Dock icon at the bottom middle of the screen, in Accessibility coordinates.
    private static var fakeDockIcon: CGRect? {
        guard UserDefaults.standard.integer(forKey: "PeekFakeDockHover") != 0,
              let screen = NSScreen.screens.first?.frame else { return nil }
        return CGRect(x: screen.midX - 24, y: screen.height - 64, width: 48, height: 48)
    }

    /// UI tests pass `-PeekFakeDockHover <pid>` (with the fake window list) to show the Dock preview
    /// for a fake app above a pretend icon at the bottom middle of the screen, with no real Dock.
    /// The keyboard tap still starts.
    private func showFakeDockHover() -> Bool {
        guard let icon = Self.fakeDockIcon else { return false }
        let pid = UserDefaults.standard.integer(forKey: "PeekFakeDockHover")
        dockPreview.hoverChanged(.app(name: "Fake", pid: pid_t(pid)), accessibilityFrame: icon)
        startWhenTrusted(watchDock: false)
        return true
    }
    #endif

    /// The keyboard tap and focus tracking only work once Accessibility is granted, so keep trying until it is.
    private func startWhenTrusted(watchDock: Bool = true) {
        Task {
            while !keyboard.start() {
                try? await Task.sleep(for: .seconds(2))
            }
            focusTracker.start()
            if watchDock { dockWatcher.start() }
        }
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Preferences…") {
            open(PreferencesView.windowID)
        }
        .keyboardShortcut(",")

        #if DEBUG
        Button("Window List (Debug)") {
            open(WindowListDebugView.windowID)
        }
        #endif

        Divider()

        Button("Quit Peek") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate()
    }
}
