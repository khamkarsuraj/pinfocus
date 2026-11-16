import Foundation

/// When an iPhone or iPad should remind the user of a phase, and what the reminder says (#109). Pure, so
/// the phone's notification scheduler is a thin wrapper and the dates and copy are unit-tested here.
public enum ReminderSchedule {
    public struct Reminder: Equatable, Sendable {
        public let date: Date
        public let title: String
        public let body: String

        public init(date: Date, title: String, body: String) {
            self.date = date
            self.title = title
            self.body = body
        }
    }

    /// iOS keeps at most 64 pending local notifications; a long phase at five minutes stays well under.
    public static let limit = 30
    /// No reminder this close to the end: the phase-end itself is the news then.
    public static let minimumLead: TimeInterval = 30

    /// "Once" nudges this long after the phase starts.
    public static let onceDelay: TimeInterval = 5 * 60

    /// The reminders for `snapshot` from `now` on. With `includeStart`, one at `now` that announces the phase:
    /// the fallback for a phone that could not put the countdown on its Lock Screen (a Live Activity can only
    /// be started while the app is in front). Then one nudge after `onceDelay`, or one per interval until
    /// shortly before the phase ends. Nothing while paused or idle.
    public static func reminders(for snapshot: TimerSnapshot, now: Date, includeStart: Bool = true) -> [Reminder] {
        guard snapshot.state == .running, let endDate = snapshot.endDate, endDate > now else { return [] }
        let latest = endDate.addingTimeInterval(-minimumLead)
        var reminders: [Reminder] = []
        if includeStart {
            reminders.append(Reminder(date: now, title: startTitle(for: snapshot), body: startBody(for: snapshot)))
        }
        let interval = snapshot.reminderFrequency.interval ?? onceDelay
        var next = now.addingTimeInterval(interval)
        while next <= latest, reminders.count < limit {
            reminders.append(Reminder(date: next, title: title(for: snapshot, at: next), body: body(for: snapshot)))
            if snapshot.reminderFrequency == .once { break }
            next = next.addingTimeInterval(interval)
        }
        return reminders
    }

    /// "Focus started · 25:00"
    public static func startTitle(for snapshot: TimerSnapshot) -> String {
        "\(snapshot.phase.displayName) started · \(PinTimeFormatter.clock(snapshot.phaseDuration))"
    }

    /// Says how to get the banner instead of this.
    public static func startBody(for snapshot: TimerSnapshot) -> String {
        "On \(snapshot.controllerName). Open Pinfocus once and the countdown stays on your Lock Screen."
    }

    /// "Time to refocus · 14:30 left"; a break says "Short break · 04:30 left".
    public static func title(for snapshot: TimerSnapshot, at date: Date) -> String {
        let remaining = PinTimeFormatter.clock(snapshot.remaining(at: date))
        if snapshot.phase.isBreak {
            return "\(snapshot.phase.displayName) · \(remaining) left"
        }
        return "Time to refocus · \(remaining) left"
    }

    /// Calm and non-judgmental, as in onboarding (#26): the phone is a reminder, not a scold.
    public static func body(for snapshot: TimerSnapshot) -> String {
        if snapshot.phase.isBreak {
            "Enjoy the break. \(snapshot.controllerName) will let you know when focus starts again."
        } else {
            "Counting down on \(snapshot.controllerName). Back to it whenever you're ready."
        }
    }
}
