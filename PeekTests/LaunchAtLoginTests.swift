import Foundation
import Testing
@testable import Peek

@MainActor
struct LaunchAtLoginTests {
    private struct Refused: LocalizedError {
        var errorDescription: String? { "macOS refused." }
    }

    @Test func startsOffWhenPeekIsNotALoginItem() {
        let model = LaunchAtLoginModel(service: FakeLoginItemService(status: .off))
        #expect(!model.isOn)
        #expect(model.failure == nil)
    }

    @Test func showsOnWhenAlreadyALoginItem() {
        #expect(LaunchAtLoginModel(service: FakeLoginItemService(status: .on)).isOn)
    }

    @Test func turningOnAndOffChangesTheLoginItem() {
        let service = FakeLoginItemService()
        let model = LaunchAtLoginModel(service: service)

        model.set(true)
        #expect(service.status == .on)
        #expect(model.isOn)

        model.set(false)
        #expect(service.status == .off)
        #expect(!model.isOn)
    }

    @Test func waitingForApprovalStillShowsOn() {
        let model = LaunchAtLoginModel(service: FakeLoginItemService(status: .needsApproval))
        #expect(model.isOn)
        #expect(model.status == .needsApproval)
    }

    @Test func aRefusedChangeKeepsTheOldStateAndSaysWhy() {
        let service = FakeLoginItemService()
        service.failure = Refused()
        let model = LaunchAtLoginModel(service: service)

        model.set(true)
        #expect(!model.isOn)
        #expect(model.failure == "macOS refused.")

        service.failure = nil
        model.set(true)
        #expect(model.isOn)
        #expect(model.failure == nil)
    }

    @Test func refreshPicksUpChangesMadeInSystemSettings() {
        let service = FakeLoginItemService(status: .on)
        let model = LaunchAtLoginModel(service: service)

        service.status = .needsApproval
        #expect(model.status == .on)
        model.refresh()
        #expect(model.status == .needsApproval)

        service.status = .off
        model.refresh()
        #expect(!model.isOn)
    }

    @Test func openingSettingsAsksTheService() {
        let service = FakeLoginItemService(status: .needsApproval)
        LaunchAtLoginModel(service: service).openLoginItemsSettings()
        #expect(service.openedSettings == 1)
    }

    @Test func testRunsNeverTouchTheRealLoginItems() throws {
        let defaults = try #require(UserDefaults(suiteName: "LaunchAtLoginTests"))
        defer { defaults.removePersistentDomain(forName: "LaunchAtLoginTests") }

        defaults.set("needsApproval", forKey: "PeekFakeLoginItem")
        #expect((LoginItemServiceFactory.make(defaults: defaults) as? FakeLoginItemService)?.status == .needsApproval)

        defaults.removeObject(forKey: "PeekFakeLoginItem")
        defaults.set("none", forKey: "PeekFakePermissions")
        #expect(LoginItemServiceFactory.make(defaults: defaults) is FakeLoginItemService)

        defaults.removeObject(forKey: "PeekFakePermissions")
        #expect(LoginItemServiceFactory.make(defaults: defaults) is SystemLoginItemService)
    }

    @Test func aChangeMadeInSystemSettingsClearsAnOldError() {
        let service = FakeLoginItemService()
        service.failure = Refused()
        let model = LaunchAtLoginModel(service: service)
        model.set(true)
        #expect(model.failure != nil)

        service.status = .on
        model.refresh()
        #expect(model.isOn)
        #expect(model.failure == nil)
    }

    @Test func turningOffWhileWaitingForApprovalTurnsItOff() {
        let service = FakeLoginItemService(status: .needsApproval)
        let model = LaunchAtLoginModel(service: service)
        model.set(false)
        #expect(!model.isOn)
    }

    @Test func aRefusedTurnOffKeepsItOnAndSaysWhy() {
        let service = FakeLoginItemService(status: .on)
        service.failure = Refused()
        let model = LaunchAtLoginModel(service: service)
        model.set(false)
        #expect(model.isOn)
        #expect(model.failure == "macOS refused.")
    }

    @Test func blockedInSystemSettingsShowsTheNoteNotTheRawError() {
        let service = BlockedLoginItemService()
        let model = LaunchAtLoginModel(service: service)
        model.set(true)
        #expect(model.status == .needsApproval)
        #expect(model.failure == nil)
    }

    @Test func theFakeWindowListAlsoUsesTheFakeLoginItem() throws {
        let defaults = try #require(UserDefaults(suiteName: "LaunchAtLoginTests.windows"))
        defer { defaults.removePersistentDomain(forName: "LaunchAtLoginTests.windows") }
        defaults.set(true, forKey: "PeekFakeWindowList")
        #expect(LoginItemServiceFactory.make(defaults: defaults) is FakeLoginItemService)
    }
}

/// macOS's behavior when the user blocked Peek under Login Items: turning on fails and it stays blocked.
private final class BlockedLoginItemService: LoginItemService {
    var status: LoginItemStatus = .off
    func turnOn() throws {
        status = .needsApproval
        throw CocoaError(.featureUnsupported)
    }
    func turnOff() throws { status = .off }
    func openLoginItemsSettings() {}
}
