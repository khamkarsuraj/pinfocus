import Foundation
import os
import PinfocusCore

/// The app's side of the focus shield (#117): turns each snapshot aimed at this device into the shared
/// `FocusShield.State` and applies it. "Not now" and the usage monitor live in the extensions and work on
/// the same state through `ShieldSystem`.
@MainActor
final class FocusShieldController {
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Shield")
    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    /// `snapshot` is the timer the Mac aims here, or nil. A snooze survives only within its own phase.
    func apply(_ snapshot: TimerSnapshot?, deviceID: String, allowed: Bool) {
        let now = now()
        var state = ShieldStateStore.load() ?? FocusShield.State(snapshot: nil, deviceID: deviceID)
        state.snapshot = snapshot
        state.deviceID = deviceID
        if let snapshot, let snooze = state.snooze, snooze.phaseID != FocusShield.phaseID(snapshot) {
            state.snooze = nil
        }
        if snapshot == nil {
            state.snooze = nil
        }
        ShieldStateStore.save(state)
        guard allowed else {
            logger.info("no Screen Time access; nothing shielded")
            return
        }
        ShieldSystem.apply(state, now: now)
    }

    /// Sync is gone or the app is leaving the phone alone: nothing stays shielded.
    func clear() {
        ShieldStateStore.save(nil)
        ShieldSystem.setShield(false)
    }
}
