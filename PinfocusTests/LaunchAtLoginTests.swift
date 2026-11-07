import Foundation
import ServiceManagement
import Testing
@testable import Pinfocus

@MainActor
private final class FakeLoginItem: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var registerError: Error?
    var unregisterError: Error?
    var registerCalls = 0
    var unregisterCalls = 0
    var openedSettings = 0

    func register() throws {
        registerCalls += 1
        if let registerError { throw registerError }
        status = .enabled
    }

    func unregister() throws {
        unregisterCalls += 1
        if let unregisterError { throw unregisterError }
        status = .notRegistered
    }

    func openLoginItemsSettings() {
        openedSettings += 1
    }
}

@MainActor
struct LaunchAtLoginTests {
    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test func reflectsTheSystemStatusNotTheCachedSetting() {
        let settings = makeSettings()
        settings.launchAtLogin = true // stale cache
        let service = FakeLoginItem()
        let controller = LaunchAtLoginController(settings: settings, service: service)
        #expect(controller.isEnabled == false)
        #expect(settings.launchAtLogin == false)
        #expect(controller.message == nil)
    }

    @Test func togglingRegistersAndUnregisters() {
        let settings = makeSettings()
        let service = FakeLoginItem()
        let controller = LaunchAtLoginController(settings: settings, service: service)

        controller.setEnabled(true)
        #expect(service.registerCalls == 1)
        #expect(controller.isEnabled == true)
        #expect(settings.launchAtLogin == true)

        controller.setEnabled(false)
        #expect(service.unregisterCalls == 1)
        #expect(controller.isEnabled == false)
        #expect(settings.launchAtLogin == false)
    }

    @Test func requiresApprovalShowsTheMessageAndOpensLoginItems() {
        let service = FakeLoginItem()
        service.status = .requiresApproval
        let controller = LaunchAtLoginController(settings: makeSettings(), service: service)
        #expect(controller.isEnabled == false)
        #expect(controller.message == .requiresApproval)
        controller.openLoginItemsSettings()
        #expect(service.openedSettings == 1)
    }

    @Test func aFailedRegisterIsShownInlineAndClearedByTheNextSuccess() {
        let service = FakeLoginItem()
        service.registerError = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "nope"])
        let controller = LaunchAtLoginController(settings: makeSettings(), service: service)

        controller.setEnabled(true)
        #expect(controller.isEnabled == false)
        #expect(controller.message == .failed("nope"))

        service.registerError = nil
        controller.setEnabled(true)
        #expect(controller.isEnabled == true)
        #expect(controller.message == nil)
    }

    @Test func refreshPicksUpAChangeMadeInSystemSettings() {
        let settings = makeSettings()
        let service = FakeLoginItem()
        let controller = LaunchAtLoginController(settings: settings, service: service)
        service.status = .enabled
        controller.refresh()
        #expect(controller.isEnabled == true)
        #expect(settings.launchAtLogin == true)
    }
}
