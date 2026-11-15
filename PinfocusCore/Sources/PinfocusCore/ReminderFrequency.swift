import Foundation

/// How often an iPhone or iPad reminds the user of a running phase (#109). Chosen on the Mac in Settings ›
/// Sync and carried in every `TimerSnapshot`, so the phone needs no settings of its own.
public enum ReminderFrequency: String, Codable, CaseIterable, Sendable {
    /// One reminder when the phase starts.
    case once
    case everyFiveMinutes
    case everyTenMinutes

    /// Seconds between repeated reminders; nil for `once`.
    public var interval: TimeInterval? {
        switch self {
        case .once: nil
        case .everyFiveMinutes: 5 * 60
        case .everyTenMinutes: 10 * 60
        }
    }

    public var displayName: String {
        switch self {
        case .once: "Once"
        case .everyFiveMinutes: "Every 5 minutes"
        case .everyTenMinutes: "Every 10 minutes"
        }
    }
}
