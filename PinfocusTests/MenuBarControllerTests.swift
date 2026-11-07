import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct MenuBarControllerTests {
    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test func statusItemHostsTheChipAndIsLabelledForVoiceOver() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        let button = controller.statusItem?.button
        #expect(controller.statusItem?.length == NSStatusItem.variableLength)
        #expect(button?.image?.isTemplate == true)
        #expect(button?.accessibilityLabel() == "Pinfocus")
        #expect(button?.accessibilityValue() as? String == "Idle")
        #expect(controller.lastContent == .idle)
    }

    @Test func chipFollowsTheEngine() async {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        engine.start()
        await Task.yield()
        controller.render()
        #expect(controller.lastContent == ChipContent(style: .focus, time: "25:00"))
        #expect(controller.statusItem?.button?.accessibilityValue() as? String == "25 minutes remaining, Focus")

        engine.pause()
        controller.render()
        #expect(controller.lastContent?.style == .paused)

        engine.skip()
        engine.start()
        controller.render()
        #expect(controller.lastContent == ChipContent(style: .breakOutlined, time: "05:00"))
    }

    @Test func engineChangesReachTheChipWithoutCallingRender() async throws {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        engine.start()
        // The controller re-renders on the next main-queue turn after `objectWillChange`.
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.lastContent?.style == .focus)
    }

    @Test func stopRemovesTheStatusItem() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        #expect(controller.statusItem != nil)
        controller.stop()
        #expect(controller.statusItem == nil)
        #expect(controller.popover == nil)
    }
}
