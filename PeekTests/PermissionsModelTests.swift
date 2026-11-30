import Foundation
import Testing
@testable import Peek

@MainActor
struct PermissionsModelTests {
    @Test func reportsNothingGrantedWhenServiceGrantsNothing() {
        let model = PermissionsModel(service: FakePermissionService(granted: []))
        #expect(model.granted.isEmpty)
        #expect(!model.allGranted)
    }

    @Test func allGrantedOnlyWhenEveryPermissionIsGranted() {
        let partial = PermissionsModel(service: FakePermissionService(granted: [.accessibility]))
        #expect(partial.isGranted(.accessibility))
        #expect(!partial.isGranted(.screenRecording))
        #expect(!partial.allGranted)

        let full = PermissionsModel(service: FakePermissionService(granted: Set(Permission.allCases)))
        #expect(full.allGranted)
    }

    @Test func requestAsksTheServiceAndPicksUpTheNewState() {
        let service = FakePermissionService(granted: [])
        let model = PermissionsModel(service: service)

        model.request(.screenRecording)

        #expect(service.requested == [.screenRecording])
        #expect(model.isGranted(.screenRecording))
        #expect(!model.isGranted(.accessibility))
    }

    @Test func refreshPicksUpChangesMadeOutsidePeek() {
        let service = FakePermissionService(granted: [])
        let model = PermissionsModel(service: service)

        service.request(.accessibility)
        #expect(!model.isGranted(.accessibility))

        model.refresh()
        #expect(model.isGranted(.accessibility))
    }

    @Test func watchPicksUpChangesMadeOutsidePeekUntilCancelled() async throws {
        let service = FakePermissionService(granted: [])
        let model = PermissionsModel(service: service)
        let watcher = Task { await model.watch(every: .milliseconds(10)) }
        defer { watcher.cancel() }

        service.request(.accessibility)

        let deadline = ContinuousClock.now + .seconds(2)
        while !model.isGranted(.accessibility), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.isGranted(.accessibility))
    }
}

@MainActor
struct FakePermissionServiceTests {
    @Test(arguments: [
        ("none", Set<Permission>()),
        ("accessibility", [.accessibility]),
        ("accessibility,screenRecording", Set(Permission.allCases)),
        (" screenRecording , bogus", [.screenRecording]),
    ] as [(String, Set<Permission>)])
    func parsesLaunchArgument(argument: String, expected: Set<Permission>) {
        #expect(FakePermissionService.parse(argument).granted == expected)
    }

    @Test func factoryUsesFakeOnlyWhenLaunchArgumentIsSet() throws {
        let suite = "PeekTests.factory"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PermissionServiceFactory.make(defaults: defaults) is SystemPermissionService)

        defaults.set("accessibility", forKey: "PeekFakePermissions")
        let service = PermissionServiceFactory.make(defaults: defaults)
        #expect((service as? FakePermissionService)?.granted == [.accessibility])
    }
}

@MainActor
struct PermissionTests {
    @Test func settingsLinksPointAtTheRightPrivacyPanes() {
        #expect(Permission.accessibility.settingsURL.absoluteString.hasSuffix("Privacy_Accessibility"))
        #expect(Permission.screenRecording.settingsURL.absoluteString.hasSuffix("Privacy_ScreenCapture"))
    }
}
