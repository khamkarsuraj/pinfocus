import Foundation
import os
import PinfocusCore

/// The app's side of the focus reminder (#117): hands each snapshot aimed at this device to `ShieldSystem`,
/// which keeps the shared `FocusShield.State` and the Screen Time monitors. "Not now" and the usage monitor
/// live in the extensions and work on the same state.
@MainActor
final class FocusShieldController {
    private let logger = Logger(subsystem: "app.pinfocus.ios", category: "Shield")
    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    /// `snapshot` is the timer the Mac aims here, or nil.
    func apply(_ snapshot: TimerSnapshot?, deviceID: String, allowed: Bool) {
        guard allowed else {
            logger.info("no Screen Time access; nothing shielded")
            return
        }
        ShieldSystem.apply(snapshot, deviceID: deviceID, now: now())
    }
}
