import AppKit
import Testing
@testable import Pinfocus

struct ActivationPolicyTests {
    @Test func dockIconShowsOnlyWhenWantedAndNotMenuBarOnly() {
        #expect(ActivationPolicyController.policy(menuBarOnly: false, showDockIcon: true) == .regular)
        #expect(ActivationPolicyController.policy(menuBarOnly: false, showDockIcon: false) == .accessory)
        #expect(ActivationPolicyController.policy(menuBarOnly: true, showDockIcon: true) == .accessory)
        #expect(ActivationPolicyController.policy(menuBarOnly: true, showDockIcon: false) == .accessory)
    }

    @Test func processStartIsKnownAndInThePast() throws {
        let start = try #require(LaunchTiming.processStartDate())
        #expect(start < Date())
        #expect(Date().timeIntervalSince(start) < 60 * 60 * 24)
    }
}
