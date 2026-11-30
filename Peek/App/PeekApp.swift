import SwiftUI

@main
struct PeekApp: App {
    @State private var permissions = PermissionsModel(service: PermissionServiceFactory.make())
    #if DEBUG
    private let windowSource = WindowSourceFactory.make()
    @State private var thumbnails = ThumbnailStore(capturer: ThumbnailCapturerFactory.make())
    #endif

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
            WindowListDebugView(source: windowSource, thumbnails: thumbnails)
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        #endif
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
