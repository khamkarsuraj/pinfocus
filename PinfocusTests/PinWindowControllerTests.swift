import AppKit
import SwiftUI
import Testing
@testable import Pinfocus

/// Mutable display list standing in for `NSScreen.screens`. Tests change it, then post the
/// screen-parameters notification the way AppKit would. Shared with `SinglePinDisplayTests`.
@MainActor
final class DisplayList {
    var displays: [PinDisplay]

    init(_ displays: [PinDisplay]) {
        self.displays = displays
    }

    func change(to displays: [PinDisplay]) {
        self.displays = displays
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
    }
}

@MainActor
struct PinWindowControllerTests {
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

    // MARK: Panel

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

    @Test func panelRoutesRightClickAndControlClickToTheContextMenuInsteadOfDragging() throws {
        let panel = PinPanel(size: .regular)
        var contextClicks = 0
        var dragEnds = 0
        panel.onContextClick = { _ in contextClicks += 1 }
        panel.onDragEnd = { dragEnds += 1 }

        panel.sendEvent(try #require(mouseEvent(.rightMouseDown, in: panel)))
        #expect(contextClicks == 1)

        panel.sendEvent(try #require(mouseEvent(.leftMouseDown, in: panel, modifiers: .control)))
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX + 40, y: panel.frame.minY))
        panel.sendEvent(try #require(mouseEvent(.leftMouseUp, in: panel)))
        #expect(contextClicks == 2)
        #expect(dragEnds == 0)

        panel.sendEvent(try #require(mouseEvent(.leftMouseDown, in: panel)))
        #expect(contextClicks == 2)
    }

    // MARK: Start, stop and settings

    @Test func opacitySettingAppliesToEveryPanel() {
        let settings = makeSettings()
        settings.pinOpacity = 0.8
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        let allAtEighty = controller.panels.values.allSatisfy { abs($0.alphaValue - 0.8) < 0.001 }
        #expect(allAtEighty)

        settings.pinOpacity = 0.4
        let allAtForty = controller.panels.values.allSatisfy { abs($0.alphaValue - 0.4) < 0.001 }
        #expect(allAtForty)
        controller.stop()
    }

    @Test func startShowsOnePanelPerDisplayAndStopReleasesThem() {
        let controller = makeController(settings: makeSettings(), displays: DisplayList([laptop, external]))
        controller.start()
        #expect(panelIDs(controller) == [1, 2])
        let allVisible = controller.panels.values.allSatisfy { $0.isVisible }
        #expect(allVisible)
        let defaultOrigin = PinWindowController.defaultOrigin(in: external.visibleFrame, size: size)
        #expect(controller.panels[2]?.frame.origin == defaultOrigin)

        controller.stop()
        #expect(controller.panels.isEmpty)
    }

    @Test func mainDisplayOnlyShowsOnePanelOnTheMenuBarDisplay() {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        #expect(panelIDs(controller) == [1])

        settings.showOnAllDisplays = true
        #expect(panelIDs(controller) == [1, 2])
        controller.stop()
    }

    @Test func hiddenPinsCreateNoPanelsAndShowingThemCreatesPanelsAgain() {
        let settings = makeSettings()
        settings.pinsVisible = false
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        #expect(controller.panels.isEmpty)

        settings.pinsVisible = true
        #expect(panelIDs(controller) == [1, 2])

        settings.pinsVisible = false
        #expect(controller.panels.isEmpty)
        controller.stop()
    }

    @Test func changingPinSizeRebuildsPanelsAtTheNewSize() {
        let settings = makeSettings()
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        settings.pinSize = .compact
        let allCompact = controller.panels.values.allSatisfy { $0.pinSize == .compact }
        let allResized = controller.panels.values.allSatisfy { $0.frame.size == PinSize.compact.dimensions }
        #expect(allCompact)
        #expect(allResized)
        #expect(controller.panels.count == 2)

        settings.pinSize = .mini
        let allMini = controller.panels.values.allSatisfy { $0.pinSize == .mini && $0.frame.size == PinSize.mini.dimensions }
        #expect(allMini && controller.panels.count == 2)
        controller.stop()
    }

    @Test func allPinsShareOneEngine() {
        let controller = makeController(settings: makeSettings(), displays: DisplayList([laptop, external, third]))
        controller.start()
        let views = controller.panels.values.compactMap { $0.contentView as? NSHostingView<PinView> }
        #expect(views.count == 3)
        let engines = Set(views.map { ObjectIdentifier($0.rootView.engine) })
        #expect(engines.count == 1)
        controller.stop()
    }

    // MARK: Display changes

    @Test func connectingADisplayAddsItsPanelAndDisconnectingRemovesIt() {
        let displays = DisplayList([laptop])
        let controller = makeController(settings: makeSettings(), displays: displays)
        controller.start()
        #expect(panelIDs(controller) == [1])

        displays.change(to: [laptop, external])
        #expect(panelIDs(controller) == [1, 2])

        displays.change(to: [laptop])
        #expect(panelIDs(controller) == [1])
        controller.stop()
    }

    @Test func lidCloseThenOpenKeepsExactlyOnePanelPerDisplay() {
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: makeSettings(), displays: displays)
        controller.start()

        // Lid closed: only the external display remains, and it now carries the menu bar.
        displays.change(to: [external])
        #expect(panelIDs(controller) == [2])

        // Lid opened: the built-in display is back.
        displays.change(to: [laptop, external])
        #expect(panelIDs(controller) == [1, 2])

        // Repeated notifications (sleep/wake fires several) never duplicate panels.
        displays.change(to: [laptop, external])
        displays.change(to: [laptop, external])
        #expect(controller.panels.count == 2)
        controller.stop()
    }

    @Test func mainDisplayOnlyPinMovesToTheMainDisplayWhenItsDisplayDisconnects() {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([external, laptop])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        #expect(panelIDs(controller) == [2])

        displays.change(to: [laptop])
        #expect(panelIDs(controller) == [1])
        controller.stop()
    }

    @Test func mainDisplayOnlyPinFollowsAMainDisplaySwap() {
        let settings = makeSettings()
        settings.showOnAllDisplays = false
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        #expect(panelIDs(controller) == [1])

        // System Settings › Displays: the external monitor becomes the main display.
        displays.change(to: [external, laptop])
        #expect(panelIDs(controller) == [2])
        controller.stop()
    }

    @Test func mirroredDisplaysShareOnePin() {
        let mirror = PinDisplay(id: laptop.id, frame: laptop.frame, visibleFrame: laptop.visibleFrame)
        let controller = makeController(settings: makeSettings(), displays: DisplayList([laptop, mirror]))
        controller.start()
        #expect(controller.panels.count == 1)
        controller.stop()
    }

    @Test func reconnectedDisplayGetsItsPinBackAtTheSavedPosition() throws {
        let settings = makeSettings()
        let displays = DisplayList([laptop, external])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()

        let dragged = NSPoint(x: external.visibleFrame.minX + 300, y: external.visibleFrame.minY + 200)
        let panel = try #require(controller.panels[2])
        panel.setFrameOrigin(dragged)
        controller.dragDidEnd(panel, id: 2)

        displays.change(to: [laptop])
        #expect(controller.panels[2] == nil)

        displays.change(to: [laptop, external])
        let restored = try #require(controller.panels[2]).frame.origin
        #expect(abs(restored.x - dragged.x) < 0.01 && abs(restored.y - dragged.y) < 0.01)
        controller.stop()
    }

    @Test func resolutionChangeKeepsThePinInTheSameCorner() throws {
        let settings = makeSettings()
        let displays = DisplayList([laptop])
        let controller = makeController(settings: settings, displays: displays)
        controller.start()
        let panel = try #require(controller.panels[1])
        panel.setFrameOrigin(NSPoint(x: laptop.visibleFrame.minX, y: laptop.visibleFrame.maxY - size.height))
        controller.dragDidEnd(panel, id: 1)

        let bigger = PinDisplay(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            visibleFrame: CGRect(x: 0, y: 65, width: 1800, height: 1065)
        )
        displays.change(to: [bigger])
        let samePanel = try #require(controller.panels[1])
        #expect(samePanel === panel)
        let topLeft = NSPoint(x: bigger.visibleFrame.minX, y: bigger.visibleFrame.maxY - size.height)
        #expect(samePanel.frame.origin == topLeft)
        controller.stop()
    }

    // MARK: Positions

    @Test func savedFractionResolvesAgainstTheDisplayAndFallsBackToTheDefaultCorner() {
        let settings = makeSettings()
        let controller = makeController(settings: settings, displays: DisplayList([laptop]))
        let visible = laptop.visibleFrame

        let fallback = PinWindowController.defaultOrigin(in: visible, size: size)
        #expect(controller.origin(for: laptop, size: size) == fallback)

        settings.pinPositions[1] = CGPoint(x: 0, y: 0)
        #expect(controller.origin(for: laptop, size: size) == visible.origin)

        settings.pinPositions[1] = CGPoint(x: 1, y: 1)
        let topRight = NSPoint(x: visible.maxX - size.width, y: visible.maxY - size.height)
        #expect(controller.origin(for: laptop, size: size) == topRight)
    }

    @Test func dragEndClampsThePinInsideItsDisplayAndSavesTheFraction() throws {
        let settings = makeSettings()
        let controller = makeController(settings: settings, displays: DisplayList([laptop, external]))
        controller.start()
        let panel = try #require(controller.panels[2])
        let visible = external.visibleFrame

        // Dragged half off the bottom-left corner of its own display.
        panel.setFrameOrigin(NSPoint(x: visible.minX - 100, y: visible.minY - 30))
        controller.dragDidEnd(panel, id: 2)
        #expect(panel.frame.origin == visible.origin)
        #expect(settings.pinPositions[2] == CGPoint(x: 0, y: 0))

        // Dragged somewhere inside: stays put, and the saved fraction restores the same origin.
        let inside = NSPoint(x: visible.minX + 50, y: visible.minY + 60)
        panel.setFrameOrigin(inside)
        controller.dragDidEnd(panel, id: 2)
        #expect(panel.frame.origin == inside)
        let restored = controller.origin(for: external, size: panel.frame.size)
        #expect(abs(restored.x - inside.x) < 0.01 && abs(restored.y - inside.y) < 0.01)
        controller.stop()
    }

    @Test func positionSurvivesHideAndShow() throws {
        let settings = makeSettings()
        let controller = makeController(settings: settings, displays: DisplayList([laptop]))
        controller.start()
        let inside = NSPoint(x: laptop.visibleFrame.minX + 80, y: laptop.visibleFrame.minY + 90)
        try #require(controller.panels[1]).setFrameOrigin(inside)
        controller.dragDidEnd(try #require(controller.panels[1]), id: 1)

        settings.pinsVisible = false
        #expect(controller.panels.isEmpty)
        settings.pinsVisible = true
        let origin = try #require(controller.panels[1]).frame.origin
        #expect(abs(origin.x - inside.x) < 0.01 && abs(origin.y - inside.y) < 0.01)
        controller.stop()
    }

    private func mouseEvent(
        _ type: NSEvent.EventType, in panel: NSPanel, modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 10, y: 10),
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )
    }
}
