import AppKit
import PinfocusCore

/// The chip's right-click menu: a minimal fallback for the popover (Start/Pause, Skip, Restart, Settings…, Quit).
///
/// Built fresh every time it opens so the first item reflects the timer state. The direct-download build
/// passes `checkForUpdates`, which adds "Check for Updates…" above Settings; the App Store build does not.
@MainActor
final class StatusMenu: NSObject {
    private let engine: TimerEngine
    private let openSettings: @MainActor () -> Void
    private let checkForUpdates: (@MainActor () -> Void)?

    init(
        engine: TimerEngine,
        openSettings: @escaping @MainActor () -> Void = PinMenu.showSettingsWindow,
        checkForUpdates: (@MainActor () -> Void)? = nil
    ) {
        self.engine = engine
        self.openSettings = openSettings
        self.checkForUpdates = checkForUpdates
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item(Self.toggleTitle(phase: engine.phase, state: engine.state), #selector(toggleTimer)))
        menu.addItem(item("Skip", #selector(skip)))
        menu.addItem(item("Restart", #selector(restart)))
        menu.addItem(.separator())
        if checkForUpdates != nil {
            menu.addItem(item("Check for Updates…", #selector(checkForUpdatesNow)))
        }
        menu.addItem(item("Settings…", #selector(showSettings)))
        menu.addItem(item("Quit Pinfocus", #selector(quit)))
        return menu
    }

    /// "Start focus" / "Start break" when idle, "Pause" while running, "Resume" when paused.
    static func toggleTitle(phase: TimerPhase, state: TimerState) -> String {
        switch state {
        case .idle: "Start \(phase.isBreak ? "break" : "focus")"
        case .running: "Pause"
        case .paused: "Resume"
        }
    }

    // No key equivalents anywhere in the app: every action is a click.
    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func toggleTimer() {
        engine.toggle()
    }

    @objc private func skip() {
        engine.skip()
    }

    @objc private func restart() {
        engine.restart()
    }

    @objc private func checkForUpdatesNow() {
        checkForUpdates?()
    }

    @objc private func showSettings() {
        openSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
