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
        #expect(controller.lastContent == ChipContent(style: .focus, time: "30:00"))
        #expect(controller.statusItem?.button?.accessibilityValue() as? String == "30 minutes remaining, Focus")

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

    /// A mouse-down in the popover or on the chip can carry no window of ours (macOS 26 routes status item
    /// clicks through the menu bar's tracking session), so it is judged by its screen location.
    @Test func windowlessClicksAreJudgedByWhereTheyLand() throws {
        // Stands in for the popover's window; the status item's window has no frame in the test host.
        let popoverWindow = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 260, height: 300),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        let inside = try #require(mouseDown(windowNumber: 0, location: NSPoint(x: 200, y: 200)))
        #expect(inside.window == nil)
        #expect(!MenuBarController.click(inside, isOutsideAllOf: [popoverWindow]))

        let justOutside = try #require(mouseDown(windowNumber: 0, location: NSPoint(x: 99, y: 200)))
        #expect(MenuBarController.click(justOutside, isOutsideAllOf: [popoverWindow]))
    }

    /// Over a display with a full-screen app the popover window stayed on the desktop Space, behind the
    /// full-screen window (2026-11-20), so it joins every Space and full-screen Spaces in particular.
    @Test func popoverWindowJoinsEverySpace() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: true
        )
        window.collectionBehavior = .ignoresCycle
        MenuBarController.joinEverySpace(window)
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(window.collectionBehavior.contains(.ignoresCycle))
    }

    @Test func outsideClickMonitorsOnlyLiveWhileThePopoverIsShown() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        #expect(controller.outsideClickMonitors.isEmpty)
        controller.stop()
        #expect(controller.outsideClickMonitors.isEmpty)
    }

    /// A kept popover would keep re-rendering `PopoverView` on every tick while closed (#33).
    @Test func aClosedPopoverIsReleasedAndTheNextShowBuildsANewOne() async {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        let first = controller.preparePopover()
        #expect(controller.popover === first)
        #expect(controller.preparePopover() === first)

        controller.popoverDidClose(Notification(name: NSPopover.didCloseNotification, object: first))
        await waitUntil { controller.popover == nil }
        #expect(controller.popover == nil)
        #expect(controller.preparePopover() !== first)
    }

    /// `location` is in the window's coordinates, or on screen when `windowNumber` names no window.
    private func mouseDown(windowNumber: Int, location: NSPoint = .zero) -> NSEvent? {
        NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: location,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
    }

    /// A transient popover closed itself under every chip click while another app was full screen (#113):
    /// the activation that `show` used to ask for was withdrawn again within a quarter of a second, and
    /// AppKit closes transient popovers when the app deactivates. The controller closes the popover itself.
    @Test func thePopoverIsClosedByTheControllerNotByAppKit() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        defer { controller.stop() }

        #expect(controller.preparePopover().behavior == .applicationDefined)
    }

    @Test func anotherAppComingForwardClosesThePopoverAndOurOwnActivationDoesNot() {
        let ours = ProcessInfo.processInfo.processIdentifier
        #expect(!MenuBarController.activationClosesPopover(pid: ours))
        #expect(MenuBarController.activationClosesPopover(pid: ours + 1))
    }

    @Test func workspaceObserversOnlyLiveWhileThePopoverIsShown() {
        let engine = TimerEngine(tickSource: ManualTickSource())
        let controller = MenuBarController(engine: engine, settings: makeSettings())
        controller.start()
        #expect(controller.workspaceObservers.isEmpty)
        controller.stop()
        #expect(controller.workspaceObservers.isEmpty)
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
