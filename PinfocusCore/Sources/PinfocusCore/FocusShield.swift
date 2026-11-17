import Foundation

/// The phone's reminder (#117): while the Mac's focus phase runs, every app on the iPhone or iPad is shielded
/// through Screen Time, and opening one shows a full-screen panel with the time left and a "Not now" button.
/// This is the pure part: whether to shield, what the panel says, and what "Not now" means for the chosen
/// reminder frequency. The app and its three Screen Time extensions share it through `ShieldStateStore`.
public enum FocusShield {
    /// What the extensions need from the app: the timer aimed at this device, and the current snooze.
    public struct State: Codable, Equatable, Sendable {
        public var snapshot: TimerSnapshot?
        public var deviceID: String
        public var snooze: Snooze?

        public init(snapshot: TimerSnapshot?, deviceID: String, snooze: Snooze? = nil) {
            self.snapshot = snapshot
            self.deviceID = deviceID
            self.snooze = snooze
        }
    }

    /// "Not now" was tapped during `phaseID`. With `until` nil the shield stays down for the rest of that
    /// phase; otherwise the usage monitor brings it back after the reminder interval of phone use, and `until`
    /// is the wall-clock fallback the app checks the next time it runs.
    public struct Snooze: Codable, Equatable, Sendable {
        public var phaseID: String
        public var until: Date?

        public init(phaseID: String, until: Date?) {
            self.phaseID = phaseID
            self.until = until
        }
    }

    /// One focus phase: a new round or a resumed phase (new end date) starts the reminder over.
    public static func phaseID(_ snapshot: TimerSnapshot) -> String {
        let end = snapshot.endDate.map { String(Int($0.timeIntervalSince1970)) } ?? "-"
        return "\(snapshot.controllerID)|\(snapshot.phase.rawValue)|\(snapshot.round)|\(end)"
    }

    /// A running focus phase aimed at this device that has not ended. Breaks, pauses and idle never shield.
    public static func wantsShield(_ snapshot: TimerSnapshot?, deviceID: String, now: Date) -> Bool {
        guard let snapshot, snapshot.phase == .focus, snapshot.state == .running, snapshot.targets(deviceID),
              let endDate = snapshot.endDate else { return false }
        return endDate > now
    }

    public static func isSnoozed(_ snooze: Snooze?, for snapshot: TimerSnapshot, now: Date) -> Bool {
        guard let snooze, snooze.phaseID == phaseID(snapshot) else { return false }
        guard let until = snooze.until else { return true }
        return until > now
    }

    /// The one answer the app and the extensions act on.
    public static func shouldShield(_ state: State, now: Date) -> Bool {
        guard let snapshot = state.snapshot, wantsShield(snapshot, deviceID: state.deviceID, now: now) else { return false }
        return !isSnoozed(state.snooze, for: snapshot, now: now)
    }

    /// What "Not now" at `now` means for `snapshot`'s reminder frequency.
    public static func snooze(_ snapshot: TimerSnapshot, from now: Date) -> Snooze {
        Snooze(phaseID: phaseID(snapshot), until: snapshot.reminderFrequency.interval.map { now.addingTimeInterval($0) })
    }

    // MARK: - Panel copy

    /// "Focus · 24:59 left"
    public static func title(for snapshot: TimerSnapshot, at now: Date) -> String {
        "\(snapshot.phase.displayName) · \(PinTimeFormatter.clock(snapshot.remaining(at: now))) left"
    }

    /// Calm and non-judgmental, as in onboarding (#26): the phone is a reminder, not a scold.
    public static func subtitle(for snapshot: TimerSnapshot) -> String {
        "Counting down on \(snapshot.controllerName). Back to it whenever you're ready."
    }

    public static let notNow = "Not now"

    /// The panel when the phase ended while nothing could lift the shield (no push, app not running).
    public static let overTitle = "Focus is over"
    public static let overSubtitle = "Nice work. Your phone is yours again."
    public static let continueButton = "Continue"
}

/// `FocusShield.State` in the app group's defaults, where the app writes it and the Screen Time extensions
/// read it. Each process is short-lived or single-purpose, so there is no cache: every call hits defaults.
public enum ShieldStateStore {
    public static let appGroup = "group.app.pinfocus"
    public static let key = "shield.state"

    public static func load(from defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> FocusShield.State? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(FocusShield.State.self, from: data)
    }

    public static func save(_ state: FocusShield.State?, to defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) {
        guard let state, let data = try? JSONEncoder().encode(state) else {
            defaults?.removeObject(forKey: key)
            return
        }
        defaults?.set(data, forKey: key)
    }
}
