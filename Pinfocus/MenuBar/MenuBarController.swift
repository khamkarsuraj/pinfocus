import AppKit
import Combine
import os
import SwiftUI

/// Owns the status item and the popover (FR-16 to FR-20).
///
/// The chip is the always-available surface, so `start()` runs in `applicationDidFinishLaunching` and the
/// status item is on screen before anything else happens (NFR Startup: within 1 s of launch; the elapsed
/// time since process start is logged under the `MenuBar` category).
///
/// Left click toggles the popover; right click or Control-click shows `StatusMenu` as a fallback. The chip
/// is re-rendered from `ChipImage` whenever the engine publishes, and skipped when nothing visible changed.
///
/// The popover closes on any click outside it, as Apple's own menu bar extras do: a transient popover
/// handles clicks inside this app, and `outsideClickMonitors` cover clicks on other apps' menu bar items,
/// which never reach this process.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let engine: TimerEngine
    private let settings: SettingsStore
    private let statusMenu: StatusMenu
    private let logger = Logger(subsystem: "app.pinfocus.mac", category: "MenuBar")

    private(set) var statusItem: NSStatusItem?
    private(set) var popover: NSPopover?
    private(set) var lastContent: ChipContent?
    private(set) var highlightPanel: ChipHighlightPanel?
    private(set) var outsideClickMonitors: [Any] = []
    private var cancellables = Set<AnyCancellable>()

    init(engine: TimerEngine, settings: SettingsStore, checkForUpdates: (@MainActor () -> Void)? = nil) {
        self.engine = engine
        self.settings = settings
        statusMenu = StatusMenu(engine: engine, checkForUpdates: checkForUpdates)
        super.init()
    }

    /// Creates the status item and keeps the chip in sync with the engine until `stop()`.
    func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Pinfocus")
        }
        render()

        // `objectWillChange` fires before the engine's properties change; hop to the next run loop turn so
        // `render()` reads the settled state. Rendering is skipped when the chip content is unchanged.
        engine.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.render() }
            .store(in: &cancellables)

        if let start = LaunchTiming.processStartDate() {
            let elapsed = Date().timeIntervalSince(start) * 1000
            logger.info("Chip shown \(elapsed, format: .fixed(precision: 0)) ms after process start")
        }
    }

    /// Removes the status item and stops observing.
    func stop() {
        cancellables.removeAll()
        popover?.performClose(nil)
        popover = nil
        removeOutsideClickMonitors()
        endHighlight()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    // MARK: - Chip

    func render() {
        let remaining = engine.remaining(at: engine.tickDate)
        let content = ChipContent.make(phase: engine.phase, state: engine.state, remaining: remaining)
        guard let button = statusItem?.button else { return }
        if content != lastContent {
            button.image = ChipImage.make(content)
            lastContent = content
        }
        let value = ChipContent.accessibilityValue(phase: engine.phase, state: engine.state, remaining: remaining)
        button.setAccessibilityValue(value)
        button.toolTip = "Pinfocus: \(value)"
    }

    // MARK: - Highlight (FR-29)

    /// Draws a ring in the accent colour around the chip for `duration` seconds, pulsing three times so
    /// the eye finds it (Screens › Onboarding — Place your first pin). With Reduce Motion the ring is
    /// still, and it appears and goes without a fade. The ring never takes mouse events.
    func highlightChip(duration: TimeInterval = 4, reduceMotion: Bool? = nil) {
        guard let button = statusItem?.button, let window = button.window else { return }
        endHighlight()
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let reduceMotion = reduceMotion ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let panel = ChipHighlightPanel(around: frame, accent: settings.accentColor)
        highlightPanel = panel
        panel.orderFrontRegardless()
        if !reduceMotion {
            panel.pulse(times: 3, over: min(duration, 2.4))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak panel] in
            guard let self, let panel, panel === highlightPanel else { return }
            if reduceMotion {
                endHighlight()
            } else {
                panel.fadeOut { [weak self] in self?.endHighlight() }
            }
        }
    }

    func endHighlight() {
        highlightPanel?.orderOut(nil)
        highlightPanel = nil
    }

    // MARK: - Click handling

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else { return togglePopover() }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showFallbackMenu()
        } else {
            togglePopover()
        }
    }

    /// Attaches the menu for one click so the status bar shows it, then detaches it again so the next
    /// left click reaches the popover.
    private func showFallbackMenu() {
        guard let statusItem else { return }
        popover?.performClose(nil)
        statusItem.menu = statusMenu.makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func togglePopover() {
        if let popover, popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button else { return }
        let popover = preparePopover()
        // Key events only reach the popover while the app is active and its window is key;
        // `popoverDidClose` hands activation back to the app the user came from.
        ActivationHelper.shared.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        installOutsideClickMonitors()
    }

    // MARK: - Outside clicks

    private static let mouseDownMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

    /// Watches for a mouse-down anywhere else while the popover is shown. The global monitor sees clicks
    /// sent to other apps, including the system's and other apps' menu bar items; the local one sees the
    /// menu bar while this app is active. Neither needs a permission for mouse events.
    private func installOutsideClickMonitors() {
        removeOutsideClickMonitors()
        let global = NSEvent.addGlobalMonitorForEvents(matching: Self.mouseDownMask) { [weak self] event in
            if let self, clickIsOutsidePopover(event) {
                Task { @MainActor in self.closePopoverForOutsideClick() }
            }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: Self.mouseDownMask) { [weak self] event in
            if let self, clickIsOutsidePopover(event) {
                Task { @MainActor in self.closePopoverForOutsideClick() }
            }
            return event
        }
        outsideClickMonitors = [global, local].compactMap { $0 }
    }

    private func removeOutsideClickMonitors() {
        outsideClickMonitors.forEach(NSEvent.removeMonitor)
        outsideClickMonitors.removeAll()
    }

    /// A click in the popover is for the popover, and a click on the chip toggles it through the button
    /// action, so both are left alone. Anything else, including the rest of the menu bar, closes it.
    ///
    /// The event's window settles it when it is one of ours. A mouse-down in a popover attached to a status
    /// item can arrive with no window of ours on it (on macOS 26 it comes through the menu bar's tracking
    /// session), so a windowless click is judged by where it landed on screen instead: taking it for an
    /// outside click closed the popover under every button press, and the press never reached the button.
    func clickIsOutsidePopover(_ event: NSEvent) -> Bool {
        let ours = [popover?.contentViewController?.view.window, statusItem?.button?.window].compactMap { $0 }
        return Self.click(event, isOutsideAllOf: ours)
    }

    /// True unless `event` is in one of `windows`, by identity or by screen position.
    static func click(_ event: NSEvent, isOutsideAllOf windows: [NSWindow]) -> Bool {
        if let window = event.window, windows.contains(where: { $0 === window }) {
            return false
        }
        // `locationInWindow` is in screen coordinates when the event has no window.
        let point = event.window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? event.locationInWindow
        return !windows.contains { $0.frame.contains(point) }
    }

    private func closePopoverForOutsideClick() {
        guard let popover, popover.isShown else { return }
        popover.performClose(nil)
    }

    /// The popover to show: the current one, or a new one after a close has released it.
    @discardableResult
    func preparePopover() -> NSPopover {
        let popover = self.popover ?? makePopover()
        self.popover = popover
        return popover
    }

    private func makePopover() -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        // Reduce Motion: the popover appears in place instead of growing out of the chip (#27).
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = self
        let view = PopoverView(engine: engine, settings: settings, dismiss: { [weak popover] in popover?.performClose(nil) })
        let host = PopoverHostingController(rootView: view)
        host.popover = popover
        popover.contentViewController = host
        return popover
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            removeOutsideClickMonitors()
            ActivationHelper.shared.yieldIfIdle()
            releasePopoverAfterClose()
        }
    }

    /// Drops the closed popover once AppKit is done with it; the next show builds a fresh one. Its SwiftUI
    /// content follows the engine for as long as it exists, so a kept popover costs a `PopoverView` body
    /// and layout pass on every tick with nothing on screen: 1.1 % CPU became 1.8 % after one open (#33).
    private func releasePopoverAfterClose() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let popover, !popover.isShown else { return }
            self.popover = nil
        }
    }
}

/// Hosts the popover content and closes it on Escape.
private final class PopoverHostingController: NSHostingController<PopoverView> {
    weak var popover: NSPopover?

    override func cancelOperation(_ sender: Any?) {
        popover?.performClose(sender)
    }
}

/// A transparent, click-through panel that draws a 2 pt rounded ring just outside the chip, above the
/// menu bar.
final class ChipHighlightPanel: NSPanel {
    static let inset: CGFloat = -4
    static let lineWidth: CGFloat = 2

    init(around chipFrame: NSRect, accent: NSColor) {
        let frame = chipFrame.insetBy(dx: Self.inset, dy: Self.inset)
        super.init(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        contentView = RingView(accent: accent)
        setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Fades the ring to a quarter and back `times` times across `seconds`. The steps are scheduled up
    /// front rather than chained on animation completions, which only arrive while the run loop spins.
    func pulse(times: Int, over seconds: TimeInterval) {
        guard times > 0 else { return }
        let half = seconds / Double(times) / 2
        for step in 0..<(times * 2) {
            let target: CGFloat = step.isMultiple(of: 2) ? 0.25 : 1
            DispatchQueue.main.asyncAfter(deadline: .now() + half * Double(step)) { [weak self] in
                guard let self, isVisible else { return }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = half
                    self.animator().alphaValue = target
                }
            }
        }
    }

    func fadeOut(then completion: @escaping @MainActor () -> Void) {
        let duration = 0.3
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            animator().alphaValue = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: completion)
    }

    private final class RingView: NSView {
        let accent: NSColor

        init(accent: NSColor) {
            self.accent = accent
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func draw(_ dirtyRect: NSRect) {
            let width = ChipHighlightPanel.lineWidth
            let radius = ChipImage.cornerRadius - ChipHighlightPanel.inset
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2), xRadius: radius, yRadius: radius)
            path.lineWidth = width
            accent.setStroke()
            path.stroke()
        }
    }
}
