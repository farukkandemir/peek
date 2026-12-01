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
    /// Step 8: only logs what the mouse is on; the Dock preview comes in step 9.
    private lazy var dockWatcher = DockWatcher { hover in
        Logger.dock.info("Dock hover: \(hover.map { String(describing: $0) } ?? "nothing", privacy: .public)")
    }
    private lazy var keyboard = KeyboardTap(trigger: Self.switcherTrigger) { [weak self] action in
        self?.switcher.handle(action)
    }

    private var spaceObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = switcher
        startWhenTrusted()
        // Reading the window list starts the background check of windows on other desktops, so do it
        // after each desktop change (and once Accessibility works, in startWhenTrusted): by the time the
        // switcher opens, helper windows are known. It waits for the desktop slide to finish, since
        // reading the list takes 5–13 ms on the main thread.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.readWindowsSoon() }
        }
    }

    private var readWindowsTask: Task<Void, Never>?

    private func readWindowsSoon() {
        readWindowsTask?.cancel()
        readWindowsTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            _ = self?.windowSource.snapshot()
        }
    }

    /// The keyboard tap and focus tracking only work once Accessibility is granted, so keep trying until it is.
    private func startWhenTrusted() {
        Task {
            while !keyboard.start() {
                try? await Task.sleep(for: .seconds(2))
            }
            focusTracker.start()
            dockWatcher.start()
            readWindowsSoon()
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
