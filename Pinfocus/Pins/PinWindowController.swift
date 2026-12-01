import AppKit
import Combine
import SwiftUI

/// A connected display as the pin controller sees it. Built from `NSScreen` in the app, by hand in tests.
struct PinDisplay: Equatable, Sendable {
    let id: DisplayID
    let frame: CGRect
    /// The frame minus the menu bar and Dock; pins live inside it.
    let visibleFrame: CGRect
    /// What the system calls the display ("Built-in Retina Display"); shown in Settings › Pins.
    let name: String

    init(id: DisplayID, frame: CGRect, visibleFrame: CGRect? = nil, name: String = "") {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame ?? frame
        self.name = name
    }

    init(screen: NSScreen) {
        self.init(id: screen.displayID, frame: screen.frame, visibleFrame: screen.visibleFrame, name: screen.localizedName)
    }

    /// `NSScreen.screens` order: the display that carries the menu bar comes first.
    @MainActor static func connected() -> [PinDisplay] {
        NSScreen.screens.map(PinDisplay.init(screen:))
    }
}

/// Owns one floating `PinPanel` per display (FR-6, FR-7, FR-13, FR-15).
///
/// Every pin mirrors the same `TimerEngine`. The panel set is reconciled against the display list on
/// every screen-parameter change (connect, disconnect, lid close, sleep/wake, main display swap,
/// resolution change) and whenever the relevant settings change: a display that disappears loses its
/// panel, and a display that appears gets one at its saved position. With "Show on all displays" off
/// there is a single pin, on the display it was last dropped on (`SettingsStore.singlePinDisplay`, #79);
/// until it is moved, and while that display is disconnected, it is on whichever display carries the
/// menu bar. With all displays on, each pin stays on its own display. On mouse-up a pin is clamped inside
/// its display's `visibleFrame` and its position is saved as a fraction of that frame (see
/// `PinPlacement`). Right-click or Control-click opens `PinMenu` (size and opacity only). The popover's
/// "Show pins" toggle flips `pinsVisible`, which this controller follows like every other setting.
/// Menu-bar-only mode (FR-20) hides the pins the
/// same way without touching `pinsVisible`, so turning it off restores them.
@MainActor
final class PinWindowController {
    /// Inset of the default position from the right edge and from the menu bar (design principle 1).
    static let defaultInset: CGFloat = 12

    private let engine: TimerEngine
    private let settings: SettingsStore
    private let displays: @MainActor () -> [PinDisplay]
    private let menu: PinMenu
    private(set) var panels: [DisplayID: PinPanel] = [:]
    private var cancellables = Set<AnyCancellable>()

    /// `displays` is read on every reconcile; tests pass a closure over a list they mutate.
    init(
        engine: TimerEngine,
        settings: SettingsStore,
        displays: @escaping @MainActor () -> [PinDisplay] = PinDisplay.connected
    ) {
        self.engine = engine
        self.settings = settings
        self.displays = displays
        menu = PinMenu(settings: settings)
    }

    /// Shows the pins and keeps them in sync with the display set and settings until `stop()`.
    func start() {
        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.reconcile() }
            .store(in: &cancellables)

        // `@Published` emits from `willSet`, so the new values are taken from the publisher rather than
        // read back from the store.
        settings.$pinsVisible
            .combineLatest(settings.$menuBarOnly, settings.$showOnAllDisplays, settings.$pinSize)
            .dropFirst()
            .sink { [weak self] visible, menuBarOnly, allDisplays, size in
                self?.reconcile(visible: visible && !menuBarOnly, allDisplays: allDisplays, size: size)
            }
            .store(in: &cancellables)

        settings.$pinOpacity
            .dropFirst()
            .sink { [weak self] opacity in
                self?.panels.values.forEach { $0.alphaValue = opacity }
            }
            .store(in: &cancellables)

        reconcile()
    }

    /// Releases every panel and stops observing.
    func stop() {
        cancellables.removeAll()
        for (id, panel) in panels {
            remove(panel, id: id)
        }
    }

    /// Makes the panel set match the displays that should carry a pin right now. Idempotent.
    func reconcile() {
        reconcile(
            visible: settings.pinsVisible && !settings.menuBarOnly,
            allDisplays: settings.showOnAllDisplays,
            size: settings.pinSize
        )
    }

    private func reconcile(visible: Bool, allDisplays: Bool, size: PinSize) {
        let wanted = Dictionary(
            targetDisplays(visible: visible, allDisplays: allDisplays).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for (id, panel) in panels where wanted[id] == nil || panel.pinSize != size {
            remove(panel, id: id)
        }
        for (id, display) in wanted {
            if let panel = panels[id] {
                // The display may have moved or changed resolution; the saved fraction keeps the pin in its corner.
                panel.setFrameOrigin(origin(for: display, size: size.dimensions))
            } else {
                panels[id] = makePanel(for: display, size: size)
            }
        }
    }

    /// Mirrored displays appear once in the list, so they share one pin.
    private func targetDisplays(visible: Bool, allDisplays: Bool) -> [PinDisplay] {
        guard visible else { return [] }
        let connected = displays()
        if allDisplays { return connected }
        let chosen = connected.first { $0.id == settings.singlePinDisplay }
        return (chosen ?? connected.first).map { [$0] } ?? []
    }

    /// The display a panel currently belongs to. The single pin changes display when it is dragged, so
    /// the drag callback looks this up instead of capturing the display it was made for.
    private func displayID(of panel: PinPanel) -> DisplayID? {
        panels.first { $0.value === panel }?.key
    }

    private func makePanel(for display: PinDisplay, size: PinSize) -> PinPanel {
        let panel = PinPanel(size: size)
        panel.contentView = NSHostingView(rootView: PinView(engine: engine, settings: settings, size: size))
        panel.setFrameOrigin(origin(for: display, size: size.dimensions))
        panel.alphaValue = settings.pinOpacity
        panel.onDragEnd = { [weak self, weak panel] in
            guard let self, let panel, let id = displayID(of: panel) else { return }
            dragDidEnd(panel, id: id)
        }
        panel.onContextClick = { [weak self, weak panel] event in
            guard let self, let view = panel?.contentView else { return }
            NSMenu.popUpContextMenu(menu.makeMenu(), with: event, for: view)
        }
        panel.orderFrontRegardless()
        return panel
    }

    private func remove(_ panel: PinPanel, id: DisplayID) {
        panel.orderOut(nil)
        panel.contentView = nil
        panels[id] = nil
    }

    // MARK: - Positions

    /// Keeps the whole pin on one display and remembers where it landed (FR-8).
    ///
    /// With all displays on, `id` is the pin's own display and the pin stays on it. With all displays off,
    /// the single pin moves to the display it was dropped on (#79): that display is remembered in
    /// `singlePinDisplay`, and dropping it back on the main display clears the choice.
    func dragDidEnd(_ panel: PinPanel, id: DisplayID) {
        let connected = displays()
        guard var display = connected.first(where: { $0.id == id }) else { return }
        if !settings.showOnAllDisplays,
           let landed = PinPlacement.landingIndex(of: panel.frame, in: connected.map(\.frame)) {
            display = connected[landed]
        }
        let size = panel.frame.size
        let origin = PinPlacement.clamped(panel.frame.origin, size: size, in: display.visibleFrame)
        if origin != panel.frame.origin {
            panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
        }
        settings.pinPositions[display.id] = PinPlacement.fraction(of: origin, size: size, in: display.visibleFrame)
        if display.id != id, panels[display.id] == nil {
            panels[id] = nil
            panels[display.id] = panel
            settings.singlePinDisplay = display.id == connected.first?.id ? nil : display.id
        }
    }

    /// The saved position for the display, resolved against its current `visibleFrame`, else the default corner.
    func origin(for display: PinDisplay, size: NSSize) -> NSPoint {
        if let fraction = settings.pinPositions[display.id] {
            return PinPlacement.origin(fraction: fraction, size: size, in: display.visibleFrame)
        }
        return Self.defaultOrigin(in: display.visibleFrame, size: size)
    }

    /// Top-right corner of `visibleFrame`: `defaultInset` from the right edge and below the menu bar.
    static func defaultOrigin(in visibleFrame: NSRect, size: NSSize) -> NSPoint {
        NSPoint(
            x: visibleFrame.maxX - size.width - defaultInset,
            y: visibleFrame.maxY - size.height - defaultInset
        )
    }
}

/// Borderless, non-activating floating panel with the configuration proven in the spike (#4).
///
/// `canBecomeKey` is false so clicks never pull keyboard focus away from the user's app (FR-7).
/// It joins every Space, sits beside full-screen apps, stays put during Mission Control and is kept
/// out of the Window menu and window cycling. The SwiftUI content draws the rounded material; the
/// panel itself is transparent.
final class PinPanel: NSPanel {
    let pinSize: PinSize
    /// Called on mouse-up after the panel was moved by a background drag.
    var onDragEnd: (() -> Void)?
    /// Called for a right-click or Control-click instead of starting a drag.
    var onContextClick: ((NSEvent) -> Void)?
    private var originAtMouseDown: NSPoint?

    init(size: PinSize) {
        pinSize = size
        super.init(
            contentRect: NSRect(origin: .zero, size: size.dimensions),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        shadow = LightOnlyShadow(window: self)
        isMovableByWindowBackground = true
        isExcludedFromWindowsMenu = true
        titleVisibility = .hidden
        acceptsMouseMovedEvents = true
        setAccessibilityLabel("Pinfocus timer")
    }

    private var shadow: LightOnlyShadow?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit performs the background drag itself; the mouse-down and mouse-up still pass through here,
    /// which is enough to notice that the frame moved between them.
    override func sendEvent(_ event: NSEvent) {
        if Self.isContextClick(event) {
            onContextClick?(event)
            return
        }
        super.sendEvent(event)
        switch event.type {
        case .leftMouseDown:
            originAtMouseDown = frame.origin
        case .leftMouseUp:
            if let start = originAtMouseDown, start != frame.origin {
                onDragEnd?()
            }
            originAtMouseDown = nil
        default:
            break
        }
    }

    private static func isContextClick(_ event: NSEvent) -> Bool {
        event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
    }
}

/// Gives a transparent floating window a drop shadow in the light appearance only. In dark mode the
/// shadow around the glass surface reads as a black border, so it is turned off there and back on when
/// the appearance changes.
final class LightOnlyShadow {
    private var observation: NSKeyValueObservation?

    init(window: NSWindow) {
        // AppKit reports appearance changes on the main thread.
        observation = window.observe(\.effectiveAppearance, options: [.initial, .new]) { window, _ in
            MainActor.assumeIsolated {
                window.hasShadow = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua
            }
        }
    }
}

extension NSScreen {
    /// `CGDirectDisplayID` of the screen; stable while the display stays connected. Falls back to a
    /// deterministic hash of the frame for screens that report no number (mirrored setups).
    var displayID: DisplayID {
        if let number = (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value {
            return number
        }
        let parts = [frame.minX, frame.minY, frame.width, frame.height].map { Int($0) }
        return parts.reduce(DisplayID(17)) { $0 &* 31 &+ DisplayID(truncatingIfNeeded: $1) }
    }
}
