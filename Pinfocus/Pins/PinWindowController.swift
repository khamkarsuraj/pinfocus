import AppKit

/// Owns one floating `NSPanel` per display (FR-6, FR-13, FR-15). Implemented in M2.
@MainActor
final class PinWindowController {
    private let engine: TimerEngine
    private let settings: SettingsStore

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
    }
}
