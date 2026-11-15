import Foundation

/// Formats a remaining time for the pin, the chip, the phone and the Live Activity: `mm:ss` on screen,
/// words for VoiceOver.
public enum PinTimeFormatter {
    /// Whole seconds left, rounded up so the display shows `25:00` for the first second, not `24:59`.
    public static func wholeSeconds(_ remaining: TimeInterval) -> Int {
        max(0, Int(remaining.rounded(.up)))
    }

    /// `mm:ss`; minutes keep growing past 99 rather than wrapping.
    public static func clock(_ remaining: TimeInterval) -> String {
        let seconds = wholeSeconds(remaining)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    /// "12 minutes 30 seconds", "1 minute", "45 seconds", "0 seconds".
    public static func spoken(_ remaining: TimeInterval) -> String {
        let seconds = wholeSeconds(remaining)
        let minutes = seconds / 60
        let rest = seconds % 60
        var parts: [String] = []
        if minutes > 0 { parts.append(unit(minutes, "minute")) }
        if rest > 0 || parts.isEmpty { parts.append(unit(rest, "second")) }
        return parts.joined(separator: " ")
    }

    private static func unit(_ count: Int, _ name: String) -> String {
        "\(count) \(name)\(count == 1 ? "" : "s")"
    }
}
