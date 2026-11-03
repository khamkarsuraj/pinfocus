import AppKit
import Combine
import SwiftUI

/// Owns one floating `PinPanel` per display (FR-6, FR-7, FR-13, FR-15).
///
/// Panels are rebuilt from `NSScreen.screens` whenever the display set changes, and released when pins
/// are hidden or their display disappears. A pin can be dragged anywhere on its own display; on mouse-up
/// it is clamped inside that display's `visibleFrame` and its position is saved as a fraction of that frame
/// (see `PinPlacement`). The show/hide surfaces arrive with #11 and connect/disconnect handling with #12.
@MainActor
final class PinWindowController {
    /// Inset of the default position from the right edge and from the menu bar (design principle 1).
    static let defaultInset: CGFloat = 12

    private let engine: TimerEngine
    private let settings: SettingsStore
    private(set) var panels: [DisplayID: PinPanel] = [:]
    private var cancellables = Set<AnyCancellable>()

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
    }

    /// Shows the pins and keeps them in sync with the display set and settings until `stop()`.
    func start() {
        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)

        // `@Published` emits from `willSet`, so the new values are taken from the publisher rather than
        // read back from the store.
        settings.$pinsVisible
            .combineLatest(settings.$showOnAllDisplays, settings.$pinSize)
            .dropFirst()
            .sink { [weak self] visible, allDisplays, size in
                self?.refresh(visible: visible, allDisplays: allDisplays, size: size)
            }
            .store(in: &cancellables)

        refresh()
    }

    /// Releases every panel and stops observing.
    func stop() {
        cancellables.removeAll()
        for (id, panel) in panels {
            remove(panel, id: id)
        }
    }

    /// Creates panels for the displays that should carry one and releases the rest.
    func refresh() {
        refresh(visible: settings.pinsVisible, allDisplays: settings.showOnAllDisplays, size: settings.pinSize)
    }

    private func refresh(visible: Bool, allDisplays: Bool, size: PinSize) {
        let screens = targetScreens(visible: visible, allDisplays: allDisplays)
        let wanted = Dictionary(screens.map { ($0.displayID, $0) }, uniquingKeysWith: { first, _ in first })
        for (id, panel) in panels where wanted[id] == nil || panel.pinSize != size {
            remove(panel, id: id)
        }
        for (id, screen) in wanted {
            if let panel = panels[id] {
                // The display may have changed resolution; the saved fraction keeps the pin in the same corner.
                panel.setFrameOrigin(origin(for: screen, id: id, size: size.dimensions))
            } else {
                panels[id] = makePanel(for: screen, id: id, size: size)
            }
        }
    }

    /// `NSScreen.screens.first` is the display that carries the menu bar.
    private func targetScreens(visible: Bool, allDisplays: Bool) -> [NSScreen] {
        guard visible else { return [] }
        return allDisplays ? NSScreen.screens : Array(NSScreen.screens.prefix(1))
    }

    private func makePanel(for screen: NSScreen, id: DisplayID, size: PinSize) -> PinPanel {
        let panel = PinPanel(size: size)
        panel.contentView = NSHostingView(rootView: PinView(engine: engine, size: size))
        panel.setFrameOrigin(origin(for: screen, id: id, size: size.dimensions))
        panel.onDragEnd = { [weak self, weak panel] in
            guard let self, let panel else { return }
            dragDidEnd(panel, id: id)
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

    /// Keeps the whole pin on its own display and remembers where it landed (FR-8).
    func dragDidEnd(_ panel: PinPanel, id: DisplayID) {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == id }) else { return }
        let size = panel.frame.size
        let origin = PinPlacement.clamped(panel.frame.origin, size: size, in: screen.visibleFrame)
        if origin != panel.frame.origin {
            panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
        }
        settings.pinPositions[id] = PinPlacement.fraction(of: origin, size: size, in: screen.visibleFrame)
    }

    /// The saved position for the display, resolved against its current `visibleFrame`, else the default corner.
    func origin(for screen: NSScreen, id: DisplayID, size: NSSize) -> NSPoint {
        if let fraction = settings.pinPositions[id] {
            return PinPlacement.origin(fraction: fraction, size: size, in: screen.visibleFrame)
        }
        return Self.defaultOrigin(in: screen.visibleFrame, size: size)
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
        hasShadow = true
        isMovableByWindowBackground = true
        isExcludedFromWindowsMenu = true
        titleVisibility = .hidden
        acceptsMouseMovedEvents = true
        setAccessibilityLabel("Pinfocus timer")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit performs the background drag itself; the mouse-down and mouse-up still pass through here,
    /// which is enough to notice that the frame moved between them.
    override func sendEvent(_ event: NSEvent) {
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
