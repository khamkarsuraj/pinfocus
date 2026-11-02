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
    private var allDisplays: Set<DisplayID> { Set(NSScreen.screens.compactMap(\.displayID)) }
    private var menuBarDisplay: Set<DisplayID> { Set(NSScreen.screens.prefix(1).compactMap(\.displayID)) }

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

    @Test func savedPositionIsUsedOnlyWhileItLandsOnTheScreen() throws {
        let screen = try #require(NSScreen.screens.first)
        let id = try #require(screen.displayID)
        let settings = makeSettings()
        let controller = makeController(settings: settings)
        let size = PinSize.regular.dimensions
        let visible = screen.visibleFrame

        let onScreen = NSPoint(x: visible.minX + 40, y: visible.minY + 40)
        settings.pinPositions[id] = onScreen
        #expect(controller.origin(for: screen, id: id, size: size) == onScreen)

        settings.pinPositions[id] = NSPoint(x: visible.maxX + 1000, y: visible.maxY + 1000)
        let fallback = PinWindowController.defaultOrigin(in: visible, size: size)
        #expect(controller.origin(for: screen, id: id, size: size) == fallback)
    }
}
