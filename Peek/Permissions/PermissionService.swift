import AppKit
import ApplicationServices

protocol PermissionService {
    func isGranted(_ permission: Permission) -> Bool
    func request(_ permission: Permission)
}

struct SystemPermissionService: PermissionService {
    func isGranted(_ permission: Permission) -> Bool {
        switch permission {
        case .accessibility: AXIsProcessTrusted()
        case .screenRecording: CGPreflightScreenCaptureAccess()
        }
    }

    func request(_ permission: Permission) {
        switch permission {
        case .accessibility:
            // Shows Apple's dialog, which adds Peek to the list and offers to open System Settings.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        case .screenRecording:
            // Adds Peek to the list; macOS only shows its own dialog the first time.
            _ = CGRequestScreenCaptureAccess()
            NSWorkspace.shared.open(permission.settingsURL)
        }
    }
}

#if DEBUG
/// Stands in for real permissions in UI tests, selected with the `-PeekFakePermissions` launch argument.
final class FakePermissionService: PermissionService {
    private(set) var granted: Set<Permission>
    private(set) var requested: [Permission] = []

    init(granted: Set<Permission>) {
        self.granted = granted
    }

    func isGranted(_ permission: Permission) -> Bool {
        granted.contains(permission)
    }

    func request(_ permission: Permission) {
        requested.append(permission)
        granted.insert(permission)
    }

    /// Parses a comma-separated list of granted permissions, e.g. "accessibility,screenRecording" or "none".
    static func parse(_ argument: String) -> FakePermissionService {
        let names = argument.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return FakePermissionService(granted: Set(names.compactMap(Permission.init(rawValue:))))
    }
}
#endif

enum PermissionServiceFactory {
    static func make(defaults: UserDefaults = .standard) -> PermissionService {
        #if DEBUG
        if let fake = defaults.string(forKey: "PeekFakePermissions") {
            return FakePermissionService.parse(fake)
        }
        #endif
        return SystemPermissionService()
    }
}
