import AppKit
import Testing
@testable import Pinfocus

/// With "Show on all displays" off, the single pin stays on whichever display it is dropped on (#79).
/// Drops go through the panel's real drag-end callback, so a pin that changed display is looked up by
/// its new display on the next drag.
@MainActor
struct SinglePinDisplayTests {
    private let laptop = PinDisplay(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 65, width: 1512, height: 884)
    )
    private let external = PinDisplay(
        id: 2,
        frame: CGRect(x: 1512, y: -98, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1512, y: -98, width: 1920, height: 1050)
    )
    private let third = PinDisplay(id: 3, frame: CGRect(x: -1440, y: 0, width: 1440, height: 900))
    private let size = PinSize.regular.dimensions

    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    private func makeController(settings: SettingsStore, displays: DisplayList) -> PinWindowController {
        PinWindowController(
            engine: TimerEngine(tickSource: ManualTickSource()),
            settings: settings,
            displays: { displays.displays }
        )
    }

    private func panelIDs(_ controller: PinWindowController) -> Set<DisplayID> {
        Set(controller.panels.keys)
    }

    /// Moves the panel and fires its drag-end callback, as a background drag ending at `origin` would.
    private func drop(_ panel: PinPanel, at origin: NSPoint) {
        panel.setFrameOrigin(origin)
        panel.onDragEnd?()
    }

    private var onExternal: NSPoint {
        NSPoint(x: external.visibleFrame.minX + 300, y: external.visibleFrame.minY + 40)
    }

    @Test func singlePinDroppedOnAnotherDisplayStaysThere() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        let panel = try #require(controller.panels[1])

        drop(panel, at: onExternal)
        #expect(panelIDs(controller) == [2])
        #expect(controller.panels[2] === panel)
        #expect(panel.frame.origin == onExternal)
        #expect(settings.singlePinDisplay == 2)
        #expect(settings.pinPositions[1] == nil)

        // The next drag is saved against the new display, and a reconcile leaves the pin where it is.
        let further = NSPoint(x: onExternal.x + 200, y: onExternal.y)
        drop(panel, at: further)
        displays.change(to: [laptop, external])
        #expect(controller.panels[2] === panel)
        let origin = panel.frame.origin
        #expect(abs(origin.x - further.x) < 0.01 && abs(origin.y - further.y) < 0.01)
        controller.stop()
    }

    @Test func singlePinDroppedHalfOffAnotherDisplayIsClampedInsideIt() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        let panel = try #require(controller.panels[1])

        // Centre past the external display's right edge; only the left part of the pin is over it.
        let visible = external.visibleFrame
        drop(panel, at: NSPoint(x: visible.maxX - 100, y: visible.minY + 40))
        #expect(controller.panels[2] === panel)
        #expect(panel.frame.origin == NSPoint(x: visible.maxX - size.width, y: visible.minY + 40))
        controller.stop()
    }

    @Test func singlePinChoiceSurvivesRelaunchAndSettingChanges() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external])
        let first = makeController(settings: settings, displays: displays)
        first.start()
        drop(try #require(first.panels[1]), at: onExternal)
        first.stop()

        let relaunched = SettingsStore(userDefaults: settings.userDefaults)
        let controller = makeController(settings: relaunched, displays: displays)
        controller.start()
        #expect(panelIDs(controller) == [2])

        relaunched.pinsVisible = false
        relaunched.pinsVisible = true
        #expect(panelIDs(controller) == [2])
        relaunched.pinSize = .compact
        #expect(panelIDs(controller) == [2])
        relaunched.showOnAllDisplays = true
        #expect(panelIDs(controller) == [1, 2])
        relaunched.showOnAllDisplays = false
        #expect(panelIDs(controller) == [2])
        controller.stop()
    }

    @Test func singlePinDroppedBackOnTheMainDisplayFollowsTheMenuBarAgain() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        let panel = try #require(controller.panels[1])

        drop(panel, at: onExternal)
        drop(panel, at: NSPoint(x: laptop.visibleFrame.minX + 200, y: laptop.visibleFrame.minY + 40))
        #expect(controller.panels[1] === panel)
        #expect(panelIDs(controller) == [1])
        #expect(settings.singlePinDisplay == nil)

        displays.change(to: [external, laptop])
        #expect(panelIDs(controller) == [2])
        controller.stop()
    }

    @Test func chosenDisplayDisconnectingMovesThePinToTheMainDisplayAndReconnectingBringsItBack() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        drop(try #require(controller.panels[1]), at: onExternal)

        displays.change(to: [laptop])
        #expect(panelIDs(controller) == [1])
        #expect(settings.singlePinDisplay == 2)

        displays.change(to: [laptop, external])
        #expect(panelIDs(controller) == [2])
        let restored = try #require(controller.panels[2]).frame.origin
        #expect(abs(restored.x - onExternal.x) < 0.01 && abs(restored.y - onExternal.y) < 0.01)
        controller.stop()
    }

    @Test func chosenDisplayKeepsThePinThroughAMainDisplaySwap() throws {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external, third])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        drop(try #require(controller.panels[1]), at: onExternal)

        displays.change(to: [third, laptop, external])
        #expect(panelIDs(controller) == [2])
        controller.stop()
    }

    @Test func withAllDisplaysOnAPinDraggedOntoAnotherDisplaySnapsBack() throws {
        let settings = makeSettings()
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        let panel = try #require(controller.panels[1])

        drop(panel, at: NSPoint(x: external.visibleFrame.minX + 300, y: 200))
        #expect(controller.panels[1] === panel)
        #expect(panelIDs(controller) == [1, 2])
        #expect(panel.frame.origin == NSPoint(x: laptop.visibleFrame.maxX - size.width, y: 200))
        #expect(settings.singlePinDisplay == nil)
        controller.stop()
    }
}
