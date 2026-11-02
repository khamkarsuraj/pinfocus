import Foundation

/// Preloads the bundled sounds and plays on `TimerEngine.phaseDidEnd` (FR-21 to FR-23). Implemented in M4.
@MainActor
final class SoundPlayer {
    private let engine: TimerEngine
    private let settings: SettingsStore

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
    }
}
