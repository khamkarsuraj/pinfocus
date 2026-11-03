import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct PinWindowControllerTests {
    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    private func makeController(settings: SettingsStore) -> PinWindowController {
        PinWindowController(engine: TimerEngine(tickSource: ManualTickSource()), settings: settings)
    }

    /// IDs of the connected displays, in `NSScreen.screens` order (the menu bar display first).
    private var allDisplays: Set<DisplayID> { Set(NSScreen.screens.map(\.displayID)) }
    private var menuBarDisplay: Set<DisplayID> { Set(NSScreen.screens.prefix(1).map(\.displayID)) }

    @Test func defaultOriginIsTopRightInsetFromMenuBar() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
        let origin = PinWindowController.defaultOrigin(in: visible, size: NSSize(width: 240, height: 72))
        #expect(origin == NSPoint(x: 1440 - 240 - 12, y: 875 - 72 - 12))
    }

    @Test func panelNeverActivatesAndFollowsEverySpace() {
        let panel = PinPanel(size: .regular)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.styleMask.contains(.borderless))
        #expect(panel.level == .floating)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(panel.hidesOnDeactivate == false)
        #expect(panel.isMovableByWindowBackground)
        #expect(panel.isOpaque == false)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.isExcludedFromWindowsMenu)
        #expect(panel.canBecomeKey == false)
        #expect(panel.canBecomeMain == false)
        #expect(panel.accessibilityLabel() == "Pinfocus timer")
        #expect(panel.frame.size == PinSize.regular.dimensions)
    }

    @Test func startShowsOnePanelPerDisplayAndStopReleasesThem() {
        let controller = makeController(settings: makeSettings())
        let expected = allDisplays
        controller.start()
        let shown = Set(controller.panels.keys)
        #expect(shown == expected)
        let allVisible = controller.panels.values.allSatisfy { $0.isVisible }
        #expect(allVisible)

        controller.stop()
        #expect(controller.panels.isEmpty)
    }

    @Test func mainDisplayOnlyShowsOnePanelOnTheMenuBarDisplay() {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let controller = makeController(settings: settings)
        let expected = menuBarDisplay
        controller.start()
        let shown = Set(controller.panels.keys)
        #expect(shown == expected)
        controller.stop()
    }

    @Test func hiddenPinsCreateNoPanelsAndShowingThemCreatesPanelsAgain() {
        let settings = makeSettings()
        settings.pinsVisible = false
        let controller = makeController(settings: settings)
        controller.start()
        #expect(controller.panels.isEmpty)

        let expected = allDisplays
        settings.pinsVisible = true
        let shown = Set(controller.panels.keys)
        #expect(shown == expected)

        settings.pinsVisible = false
        #expect(controller.panels.isEmpty)
        controller.stop()
    }

    @Test func changingPinSizeRebuildsPanelsAtTheNewSize() {
        let settings = makeSettings()
        let controller = makeController(settings: settings)
        controller.start()
        settings.pinSize = .compact
        let allCompact = controller.panels.values.allSatisfy { $0.pinSize == .compact }
        let allResized = controller.panels.values.allSatisfy { $0.frame.size == PinSize.compact.dimensions }
        #expect(allCompact)
        #expect(allResized)
        controller.stop()
    }

    @Test func savedFractionResolvesAgainstTheDisplayAndFallsBackToTheDefaultCorner() throws {
        let screen = try #require(NSScreen.screens.first)
        let id = screen.displayID
        let settings = makeSettings()
        let controller = makeController(settings: settings)
        let size = PinSize.regular.dimensions
        let visible = screen.visibleFrame

        let fallback = PinWindowController.defaultOrigin(in: visible, size: size)
        #expect(controller.origin(for: screen, id: id, size: size) == fallback)

        settings.pinPositions[id] = CGPoint(x: 0, y: 0)
        #expect(controller.origin(for: screen, id: id, size: size) == visible.origin)

        settings.pinPositions[id] = CGPoint(x: 1, y: 1)
        let topRight = NSPoint(x: visible.maxX - size.width, y: visible.maxY - size.height)
        #expect(controller.origin(for: screen, id: id, size: size) == topRight)
    }

    @Test func dragEndClampsThePinInsideItsDisplayAndSavesTheFraction() throws {
        let screen = try #require(NSScreen.screens.first)
        let id = screen.displayID
        let settings = makeSettings()
        let controller = makeController(settings: settings)
        controller.start()
        let panel = try #require(controller.panels[id])
        let visible = screen.visibleFrame

        // Dragged half off the bottom-left corner.
        panel.setFrameOrigin(NSPoint(x: visible.minX - 100, y: visible.minY - 30))
        controller.dragDidEnd(panel, id: id)
        #expect(panel.frame.origin == visible.origin)
        #expect(settings.pinPositions[id] == CGPoint(x: 0, y: 0))

        // Dragged somewhere inside: stays put, and the saved fraction restores the same origin.
        let inside = NSPoint(x: visible.minX + 50, y: visible.minY + 60)
        panel.setFrameOrigin(inside)
        controller.dragDidEnd(panel, id: id)
        #expect(panel.frame.origin == inside)
        let restored = controller.origin(for: screen, id: id, size: panel.frame.size)
        #expect(abs(restored.x - inside.x) < 0.01 && abs(restored.y - inside.y) < 0.01)
        controller.stop()
    }

    @Test func positionSurvivesHideAndShow() throws {
        let screen = try #require(NSScreen.screens.first)
        let id = screen.displayID
        let settings = makeSettings()
        let controller = makeController(settings: settings)
        controller.start()
        let visible = screen.visibleFrame
        let inside = NSPoint(x: visible.minX + 80, y: visible.minY + 90)
        try #require(controller.panels[id]).setFrameOrigin(inside)
        controller.dragDidEnd(try #require(controller.panels[id]), id: id)

        settings.pinsVisible = false
        #expect(controller.panels.isEmpty)
        settings.pinsVisible = true
        let origin = try #require(controller.panels[id]).frame.origin
        #expect(abs(origin.x - inside.x) < 0.01 && abs(origin.y - inside.y) < 0.01)
        controller.stop()
    }

    @Test func panelReportsDragEndOnlyWhenTheFrameMovedBetweenMouseDownAndUp() throws {
        let panel = PinPanel(size: .regular)
        var dragEnds = 0
        panel.onDragEnd = { dragEnds += 1 }

        let down = try #require(mouseEvent(.leftMouseDown, in: panel))
        let up = try #require(mouseEvent(.leftMouseUp, in: panel))
        panel.sendEvent(down)
        panel.sendEvent(up)
        #expect(dragEnds == 0)

        panel.sendEvent(down)
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX + 40, y: panel.frame.minY))
        panel.sendEvent(up)
        #expect(dragEnds == 1)
    }

    private func mouseEvent(_ type: NSEvent.EventType, in panel: NSPanel) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 10, y: 10),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
    }
}
