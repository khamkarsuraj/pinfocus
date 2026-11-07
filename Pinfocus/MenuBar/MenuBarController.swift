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
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let engine: TimerEngine
    private let settings: SettingsStore
    private let statusMenu: StatusMenu
    private let logger = Logger(subsystem: "app.pinfocus.mac", category: "MenuBar")

    private(set) var statusItem: NSStatusItem?
    private(set) var popover: NSPopover?
    private(set) var lastContent: ChipContent?
    private var cancellables = Set<AnyCancellable>()

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
        statusMenu = StatusMenu(engine: engine)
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
        let popover = self.popover ?? makePopover()
        self.popover = popover
        // Key events only reach the popover while the app is active and its window is key;
        // `popoverDidClose` hands activation back to the app the user came from.
        ActivationHelper.shared.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func makePopover() -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let view = PopoverView(engine: engine, settings: settings, dismiss: { [weak popover] in popover?.performClose(nil) })
        let host = PopoverHostingController(rootView: view)
        host.popover = popover
        popover.contentViewController = host
        return popover
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            ActivationHelper.shared.yieldIfIdle()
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
