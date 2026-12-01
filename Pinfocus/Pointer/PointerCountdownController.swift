import AppKit
import Combine
import PinfocusCore
import SwiftUI

/// Shows `PointerCountdown` in a small click-through panel that follows the pointer onto any screen (#75).
///
/// Driven by `TimerEngine.didTick`, which fires once a second only while the engine runs and never on the
/// tick that ends the phase, so the bubble appears with 5 or 10 seconds left (`pointerCountdownSeconds`) and
/// its last number is 1, the same number the pin shows. It goes away when the phase changes (it ran out, was skipped, or auto-start began
/// the next one), when the engine stops running (pause, reset), and when the setting is turned off or
/// shortened past it. The pointer monitors exist only while the bubble is up, so the feature costs nothing
/// outside those seconds
/// (NFR CPU); each tick also re-places the bubble, in case a monitor is never called.
@MainActor
final class PointerCountdownController {
    static let fadeDuration: TimeInterval = 0.15

    private let engine: TimerEngine
    private let settings: SettingsStore
    private let pointerLocation: @MainActor () -> CGPoint
    private let screenFrames: @MainActor () -> [CGRect]
    /// What the bubble says now; nil while it is hidden.
    private(set) var countdown: PointerCountdown?
    private(set) var panel: PointerCountdownPanel?
    private var hostingView: NSHostingView<PointerCountdownView>?
    private var pointerMonitors: [Any] = []
    private var cancellables = Set<AnyCancellable>()

    /// True while the bubble is listening for pointer moves.
    var isFollowingPointer: Bool { !pointerMonitors.isEmpty }

    /// `pointerLocation` and `screenFrames` are in screen coordinates (origin at the bottom left of the
    /// display with the menu bar); tests pass closures over values they change.
    init(
        engine: TimerEngine,
        settings: SettingsStore,
        pointerLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        screenFrames: @escaping @MainActor () -> [CGRect] = { NSScreen.screens.map(\.frame) }
    ) {
        self.engine = engine
        self.settings = settings
        self.pointerLocation = pointerLocation
        self.screenFrames = screenFrames
    }

    func start() {
        engine.didTick
            .sink { [weak self] remaining in self?.engineDidTick(remaining: remaining) }
            .store(in: &cancellables)
        // `@Published` emits from `willSet`; only the new value is used, never read back from the engine.
        engine.$state
            .filter { $0 != .running }
            .sink { [weak self] _ in self?.hide() }
            .store(in: &cancellables)
        engine.$phase
            .dropFirst()
            .sink { [weak self] _ in self?.hide() }
            .store(in: &cancellables)
        settings.$pointerCountdownEnabled
            .filter { !$0 }
            .sink { [weak self] _ in self?.hide() }
            .store(in: &cancellables)
    }

    func stop() {
        cancellables.removeAll()
        hide()
    }

    // MARK: - Showing

    private func engineDidTick(remaining: TimeInterval) {
        guard settings.pointerCountdownEnabled,
              let countdown = PointerCountdown(
                  remaining: remaining, upcoming: engine.nextPhase, length: settings.pointerCountdownSeconds
              )
        else {
            hide()
            return
        }
        show(countdown)
    }

    private func show(_ countdown: PointerCountdown) {
        let wasHidden = self.countdown == nil
        self.countdown = countdown
        let view = PointerCountdownView(countdown: countdown, accent: Color(nsColor: settings.accentColor))
        let panel: PointerCountdownPanel
        if let existing = self.panel, let hostingView {
            panel = existing
            hostingView.rootView = view
        } else {
            panel = PointerCountdownPanel()
            let hostingView = NSHostingView(rootView: view)
            // The panel is sized here from the fitting size, which needs the intrinsic size; the hosting view
            // is not allowed to set the window's minimum and maximum sizes.
            hostingView.sizingOptions = [.intrinsicContentSize]
            panel.contentView = hostingView
            self.panel = panel
            self.hostingView = hostingView
        }
        if let size = hostingView?.fittingSize, size != panel.frame.size {
            panel.setContentSize(size)
            panel.invalidateShadow()
        }
        followPointer()
        guard wasHidden else { return }
        startFollowingPointer()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 1
        }
    }

    /// Fades the bubble out and stops following the pointer. Safe to call when it is already hidden.
    func hide() {
        guard countdown != nil else { return }
        countdown = nil
        stopFollowingPointer()
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fadeDuration) { [weak self] in
            // A countdown that began during the fade keeps the panel.
            guard let self, countdown == nil else { return }
            panel.orderOut(nil)
        }
    }

    // MARK: - Following the pointer

    /// Moves the bubble beside the pointer, on whichever screen the pointer is on.
    func followPointer() {
        guard let panel else { return }
        let pointer = pointerLocation()
        let screen = PointerCountdownPlacement.screen(containing: pointer, in: screenFrames())
        panel.setFrameOrigin(PointerCountdownPlacement.origin(pointer: pointer, size: panel.frame.size, screen: screen))
    }

    /// Moves and drags anywhere on screen (global) and over the app's own windows (local). Watching the
    /// mouse needs no permission, unlike the keyboard.
    private func startFollowingPointer() {
        guard pointerMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.followPointer() }
            return event
        }
        pointerMonitors = [global, local].compactMap { $0 }
    }

    private func stopFollowingPointer() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors.removeAll()
    }
}

/// Borderless, non-activating panel for the countdown bubble. Like `PinPanel` it never becomes key, joins
/// every Space, sits beside full-screen apps and is kept out of the Window menu and window cycling. Unlike
/// a pin it ignores the mouse, so clicks land on whatever is under the pointer, and it floats at status-bar
/// level, above the pins but below open menus.
final class PointerCountdownPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: PointerCountdownView.height),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        shadow = LightOnlyShadow(window: self)
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        titleVisibility = .hidden
        setAccessibilityLabel("Pinfocus countdown")
    }

    private var shadow: LightOnlyShadow?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
