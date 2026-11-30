import Observation

@Observable
final class PermissionsModel {
    private(set) var granted: Set<Permission> = []
    private let service: PermissionService

    init(service: PermissionService) {
        self.service = service
        refresh()
    }

    var allGranted: Bool {
        Permission.allCases.allSatisfy(granted.contains)
    }

    func isGranted(_ permission: Permission) -> Bool {
        granted.contains(permission)
    }

    /// macOS sends no notice when a permission changes, so callers poll this.
    func refresh() {
        let current = Set(Permission.allCases.filter(service.isGranted))
        if current != granted {
            granted = current
        }
    }

    /// Refreshes until the calling task is cancelled, e.g. when the Preferences window closes.
    func watch(every interval: Duration = .seconds(1)) async {
        while !Task.isCancelled {
            refresh()
            try? await Task.sleep(for: interval)
        }
    }

    func request(_ permission: Permission) {
        service.request(permission)
        refresh()
    }
}
