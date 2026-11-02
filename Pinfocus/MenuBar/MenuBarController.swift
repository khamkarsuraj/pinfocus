import AppKit

/// Renders the chip into an `NSStatusItem` and hosts the popover (FR-16 to FR-20). Implemented in M3.
@MainActor
final class MenuBarController {
    private let engine: TimerEngine
    private let settings: SettingsStore

    init(engine: TimerEngine, settings: SettingsStore) {
        self.engine = engine
        self.settings = settings
    }
}
