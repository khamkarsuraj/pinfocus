import Foundation

/// How often an iPhone or iPad shows the focus reminder again after "Not now" (#117). Chosen on the Mac in
/// Settings › Sync and carried in every `TimerSnapshot`, so the phone needs no settings of its own.
public enum ReminderFrequency: String, Codable, CaseIterable, Sendable {
    /// "Not now" dismisses the reminder for the rest of the focus phase.
    case once
    /// "Not now" dismisses it until the phone has been used for another five minutes.
    case everyFiveMinutes
    case everyTenMinutes

    /// Minutes of phone use before the reminder comes back; nil for `once`.
    public var interval: TimeInterval? {
        switch self {
        case .once: nil
        case .everyFiveMinutes: 5 * 60
        case .everyTenMinutes: 10 * 60
        }
    }

    public var displayName: String {
        switch self {
        case .once: "Once per focus"
        case .everyFiveMinutes: "Again after 5 minutes"
        case .everyTenMinutes: "Again after 10 minutes"
        }
    }
}
