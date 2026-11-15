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

    /// The reminders for `snapshot` from `now` on. One at `now` for every frequency, then one per interval
    /// until shortly before the phase ends. Nothing while paused or idle.
    public static func reminders(for snapshot: TimerSnapshot, now: Date) -> [Reminder] {
        guard snapshot.state == .running, let endDate = snapshot.endDate, endDate > now else { return [] }
        var dates = [now]
        if let interval = snapshot.reminderFrequency.interval {
            var next = now.addingTimeInterval(interval)
            while next <= endDate.addingTimeInterval(-minimumLead), dates.count < limit {
                dates.append(next)
                next = next.addingTimeInterval(interval)
            }
        }
        return dates.enumerated().map { index, date in
            Reminder(date: date, title: title(for: snapshot, at: date, repeated: index > 0), body: body(for: snapshot))
        }
    }

    /// "Focus · 24:30 left" at the start; the repeated nudges say "Time to refocus · 14:30 left".
    public static func title(for snapshot: TimerSnapshot, at date: Date, repeated: Bool = false) -> String {
        let remaining = PinTimeFormatter.clock(snapshot.remaining(at: date))
        if repeated, !snapshot.phase.isBreak {
            return "Time to refocus · \(remaining) left"
        }
        return "\(snapshot.phase.displayName) · \(remaining) left"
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
