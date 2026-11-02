import Foundation
import KeyboardShortcuts

/// Registers the global shortcut handlers (FR-2, FR-9).
///
/// KeyboardShortcuts uses Carbon hot keys, so this works from any app, over full-screen apps,
/// and without the Accessibility permission. The recorder UI lives in Settings › Shortcuts (M4);
/// the on-screen HUD is a separate M4 issue.
@MainActor
final class ShortcutController {
    private let engine: TimerEngine
    private let settings: SettingsStore

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
    }

    func register() {
        KeyboardShortcuts.onKeyUp(for: .toggleTimer) { [weak self] in
            self?.engine.toggle()
        }
        KeyboardShortcuts.onKeyUp(for: .skipPhase) { [weak self] in
            self?.engine.skip()
        }
        KeyboardShortcuts.onKeyUp(for: .togglePins) { [weak self] in
            self?.settings.pinsVisible.toggle()
        }
    }

    func unregister() {
        KeyboardShortcuts.disable(.toggleTimer, .skipPhase, .togglePins)
    }
}
