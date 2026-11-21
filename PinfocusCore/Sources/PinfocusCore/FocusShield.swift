import Foundation

/// The phone's reminder (#117): while the Mac's focus phase runs and the phone is being used, a full-screen
/// panel pops over whatever app is open, with the time left and a "Not now" button. Under it is a Screen
/// Time shield, applied only at the moment a reminder is due and lifted by "Not now", so the Home Screen is
/// not dimmed for the whole phase. This is the pure part: whether the shield should be up right now, what
/// the panel says, and what "Not now" means for the chosen reminder frequency. The app and its three
/// Screen Time extensions share it through `ShieldStateStore`.
public enum FocusShield {
    /// What the extensions need from the app: the timer aimed at this device and where the reminder stands.
    public struct State: Codable, Equatable, Sendable {
        public var snapshot: TimerSnapshot?
        public var deviceID: String
        /// The focus phase `due` and `doneForPhase` refer to; a new phase resets both.
        public var phaseID: String?
        /// A reminder is due: the usage monitor fired, and the shield is up until "Not now".
        public var due: Bool
        /// "Not now" with the reminder set to once per focus: nothing more this phase.
        public var doneForPhase: String?

        public init(snapshot: TimerSnapshot?, deviceID: String, phaseID: String? = nil, due: Bool = false, doneForPhase: String? = nil) {
            self.snapshot = snapshot
            self.deviceID = deviceID
            self.phaseID = phaseID
            self.due = due
            self.doneForPhase = doneForPhase
        }
    }

    /// Phone use during focus before the first reminder. Screen Time counts use in whole minutes.
    public static let firstReminderAfter: TimeInterval = 60

    /// One focus phase: a new round or a resumed phase (new end date) starts the reminder over.
    public static func phaseID(_ snapshot: TimerSnapshot) -> String {
        let end = snapshot.endDate.map { String(Int($0.timeIntervalSince1970)) } ?? "-"
        return "\(snapshot.controllerID)|\(snapshot.phase.rawValue)|\(snapshot.round)|\(end)"
    }

    /// A running focus phase aimed at this device that has not ended. Breaks, pauses and idle never remind.
    public static func wantsReminders(_ snapshot: TimerSnapshot?, deviceID: String, now: Date) -> Bool {
        guard let snapshot, snapshot.phase == .focus, snapshot.state == .running, snapshot.targets(deviceID),
              let endDate = snapshot.endDate else { return false }
        return endDate > now
    }

    /// Reminders are wanted and "Not now" has not ended them for this phase: the usage monitor should run.
    public static func isArmed(_ state: State, now: Date) -> Bool {
        guard let snapshot = state.snapshot, wantsReminders(snapshot, deviceID: state.deviceID, now: now) else { return false }
        return state.doneForPhase != phaseID(snapshot)
    }

    /// The one answer the panel and the shield act on: armed, and a reminder is due.
    public static func shouldShield(_ state: State, now: Date) -> Bool {
        isArmed(state, now: now) && state.due
    }

    /// `state` brought up to date with `snapshot`: a new phase (or none) forgets the old reminder.
    public static func updated(_ state: State, with snapshot: TimerSnapshot?, deviceID: String) -> State {
        var next = state
        next.snapshot = snapshot
        next.deviceID = deviceID
        let phaseID = snapshot.map(Self.phaseID)
        if phaseID != state.phaseID {
            next.phaseID = phaseID
            next.due = false
            next.doneForPhase = nil
        }
        return next
    }

    /// The usage monitor fired: the reminder is due.
    public static func reminderDue(_ state: State) -> State {
        var next = state
        next.due = true
        return next
    }

    /// "Not now": the shield comes down. Returns the state and how much more phone use brings the reminder
    /// back, or nil when the reminder is once per focus.
    public static func notNow(_ state: State) -> (state: State, nextAfter: TimeInterval?) {
        var next = state
        next.due = false
        guard let snapshot = state.snapshot else { return (next, nil) }
        if let interval = snapshot.reminderFrequency.interval {
            return (next, interval)
        }
        next.doneForPhase = phaseID(snapshot)
        return (next, nil)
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
