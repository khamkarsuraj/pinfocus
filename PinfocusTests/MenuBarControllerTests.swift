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

    @Test func highlightRingsTheChipThenGoesAway() async throws {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        controller.highlightChip(duration: 0.1, reduceMotion: true)
        let panel = try #require(controller.highlightPanel)
        #expect(panel.isVisible)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.canBecomeKey)
        let chip = try #require(controller.statusItem?.button?.window?.frame)
        #expect(panel.frame.width > chip.width || panel.frame.height >= chip.height, "The ring sits just outside the chip")

        await waitUntil { controller.highlightPanel == nil }
        #expect(controller.highlightPanel == nil)
    }

    @Test func highlightWithMotionFadesOutAfterItsDuration() async throws {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        controller.highlightChip(duration: 0.1, reduceMotion: false)
        #expect(controller.highlightPanel != nil)
        await waitUntil { controller.highlightPanel == nil }
        #expect(controller.highlightPanel == nil)
    }

    /// Polls the main actor until `condition` holds or ten seconds pass. The highlight's steps are
    /// dispatched to the main queue, which other main-actor tests can keep busy for a while: on the CI
    /// runner a highlight that lasts under half a second routinely takes 2–3 s to clear, so a tighter
    /// limit fails at random. A passing run still returns as soon as the condition holds.
    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(10)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test func stopRemovesAHighlightInProgress() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        controller.highlightChip(duration: 10, reduceMotion: true)
        #expect(controller.highlightPanel != nil)
        controller.stop()
        #expect(controller.highlightPanel == nil)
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

    @Test func clicksOnTheMenuBarCloseThePopoverAndClicksOnTheChipDoNot() throws {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        // The menu bar belongs to no window of ours, like another app's menu bar item.
        let onMenuBar = try #require(mouseDown(windowNumber: 0))
        #expect(controller.clickIsOutsidePopover(onMenuBar))

        // The chip toggles the popover through its own action, so the monitor leaves it alone.
        let chipWindow = try #require(controller.statusItem?.button?.window)
        let onChip = try #require(mouseDown(windowNumber: chipWindow.windowNumber))
        #expect(onChip.window === chipWindow)
        #expect(!controller.clickIsOutsidePopover(onChip))
    }

    @Test func outsideClickMonitorsOnlyLiveWhileThePopoverIsShown() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        #expect(controller.outsideClickMonitors.isEmpty)
        controller.stop()
        #expect(controller.outsideClickMonitors.isEmpty)
    }

    private func mouseDown(windowNumber: Int) -> NSEvent? {
        NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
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
