import Foundation
import Observation
import ServiceManagement

/// Whether macOS opens Peek when you log in, as listed in System Settings → General → Login Items.
enum LoginItemStatus: String {
    case off
    case on
    /// Turned on, but switched off under Login Items in System Settings: only the user can allow it there.
    case needsApproval
}

protocol LoginItemService {
    var status: LoginItemStatus { get }
    func turnOn() throws
    func turnOff() throws
    func openLoginItemsSettings()
}

/// Apple's login item API for the app itself. It registers the copy of Peek that is running.
struct SystemLoginItemService: LoginItemService {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    func turnOn() throws { try SMAppService.mainApp.register() }
    func turnOff() throws { try SMAppService.mainApp.unregister() }
    func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// What the Preferences switch shows. Off until the user turns it on.
@Observable
final class LaunchAtLoginModel {
    private(set) var status: LoginItemStatus = .off
    /// Why the last change didn't work, shown under the switch.
    private(set) var failure: String?
    private let service: LoginItemService

    init(service: LoginItemService) {
        self.service = service
        refresh()
    }

    /// The switch is on also while it waits for approval: the user did turn it on.
    var isOn: Bool { status != .off }

    func set(_ on: Bool) {
        // Cleared first, so even a repeat of the same failure is a change, and the switch, which flipped
        // on screen at the click, is redrawn back.
        failure = nil
        do {
            if on { try service.turnOn() } else { try service.turnOff() }
        } catch {
            failure = error.localizedDescription
        }
        refresh()
        // Blocked under Login Items: the "Open Login Items" note says what to do; the raw error doesn't.
        if status == .needsApproval { failure = nil }
    }

    /// The user can change it in System Settings too, so the Preferences window re-reads it.
    /// A change made there also clears an old error.
    func refresh() {
        let current = service.status
        if current != status {
            status = current
            failure = nil
        }
    }

    func openLoginItemsSettings() {
        service.openLoginItemsSettings()
    }
}

#if DEBUG
/// Stands in for the real login item in tests, selected with the `-PeekFakeLoginItem off|on|needsApproval`
/// launch argument (so UI tests never add Peek to the real Login Items).
final class FakeLoginItemService: LoginItemService {
    var status: LoginItemStatus
    /// Set to make the next change fail, like macOS refusing it.
    var failure: Error?
    private(set) var openedSettings = 0

    init(status: LoginItemStatus = .off) {
        self.status = status
    }

    func turnOn() throws {
        if let failure { throw failure }
        status = .on
    }

    /// Like macOS refusing a change; `-PeekFakeLoginItemFails YES` in UI tests.
    struct Refused: LocalizedError {
        var errorDescription: String? { "macOS didn't allow the change." }
    }

    func turnOff() throws {
        if let failure { throw failure }
        status = .off
    }

    func openLoginItemsSettings() {
        openedSettings += 1
    }
}
#endif

enum LoginItemServiceFactory {
    static func make(defaults: UserDefaults = .standard) -> LoginItemService {
        #if DEBUG
        if let fake = defaults.string(forKey: "PeekFakeLoginItem") {
            let service = FakeLoginItemService(status: LoginItemStatus(rawValue: fake) ?? .off)
            if defaults.bool(forKey: "PeekFakeLoginItemFails") { service.failure = FakeLoginItemService.Refused() }
            return service
        }
        // Other UI tests mustn't touch the real Login Items either. A new UI test should pass one of these.
        if defaults.string(forKey: "PeekFakePermissions") != nil || defaults.bool(forKey: "PeekFakeWindowList") {
            return FakeLoginItemService()
        }
        #endif
        return SystemLoginItemService()
    }
}
