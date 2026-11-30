import SwiftUI

@main
struct PeekApp: App {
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
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Preferences…") {
            openWindow(id: PreferencesView.windowID)
            NSApp.activate()
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit Peek") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
