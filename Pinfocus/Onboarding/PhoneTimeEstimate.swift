import Foundation

/// The four answers to "How many times an hour do you pick up your phone?" (Screens › Onboarding — Phone
/// check). Each one stands for a range; `pickupsPerHour` is the single number the estimate uses and the
/// value stored in `SettingsStore.phonePickupsPerHour`.
enum PhonePickupOption: Int, CaseIterable, Identifiable, Sendable {
    case rarely = 2
    case sometimes = 4
    case often = 8
    case constantly = 12

    var id: Int { rawValue }

    /// The representative pickups per hour for the range, e.g. 4 for "3–5".
    var pickupsPerHour: Int { rawValue }

    /// "1–2", "3–5", "6–10", "10+"
    var rangeText: String {
        switch self {
        case .rarely: "1–2"
        case .sometimes: "3–5"
        case .often: "6–10"
        case .constantly: "10+"
        }
    }

    /// The small word under the range: "rarely", "sometimes", "often", "constantly".
    var hint: String {
        switch self {
        case .rarely: "rarely"
        case .sometimes: "sometimes"
        case .often: "often"
        case .constantly: "constantly"
        }
    }

    /// "1 to 2 times an hour, rarely" for VoiceOver, where the en dash would be read as a hyphen.
    var spoken: String {
        switch self {
        case .rarely: "1 to 2 times an hour, rarely"
        case .sometimes: "3 to 5 times an hour, sometimes"
        case .often: "6 to 10 times an hour, often"
        case .constantly: "more than 10 times an hour, constantly"
        }
    }

    /// The option whose range holds `pickupsPerHour`, so a stored answer selects its card again.
    static func matching(pickupsPerHour: Int) -> PhonePickupOption {
        switch pickupsPerHour {
        case ..<3: .rarely
        case 3...5: .sometimes
        case 6...10: .often
        default: .constantly
        }
    }
}

/// FR-27: how much of the working day goes to the phone, from the three onboarding answers.
///
/// `hoursPerDay = pickupsPerHour × minutesPerPickup × workHoursPerDay / 60` and
/// `hoursPerWeek = hoursPerDay × 5` (work days). Both are kept unrounded here; the formatter rounds to one
/// decimal when it builds the sentence. Pure value type, no I/O, so it is trivially testable.
struct PhoneTimeEstimate: Equatable, Sendable {
    static let workDaysPerWeek = 5

    let hoursPerDay: Double
    let hoursPerWeek: Double

    init(pickupsPerHour: Int, minutesPerPickup: Int, workHoursPerDay: Int) {
        let perDay = Double(max(0, pickupsPerHour)) * Double(max(0, minutesPerPickup)) * Double(max(0, workHoursPerDay)) / 60
        hoursPerDay = perDay
        hoursPerWeek = perDay * Double(Self.workDaysPerWeek)
    }

    // MARK: - Formatting

    /// A quantity of time as the result screen shows it: a number and a unit word kept apart so the
    /// number can be set large. "2.1" + "hours a day", "45" + "minutes a day".
    struct FormattedTime: Equatable, Sendable {
        let number: String
        /// "hours" or "minutes" (singular when the number is exactly 1).
        let unit: String

        var text: String { "\(number) \(unit)" }
    }

    /// Hours rounded to one decimal, with the decimal dropped when it is zero: "2.1 hours", "11 hours",
    /// "1 hour". Under an hour it switches to whole minutes: "45 minutes". Zero reads "0 minutes".
    static func format(hours: Double, locale: Locale = .current) -> FormattedTime {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.roundingMode = .halfUp

        if hours < 1 {
            let minutes = (hours * 60).rounded()
            formatter.maximumFractionDigits = 0
            let number = formatter.string(from: NSNumber(value: minutes)) ?? "\(Int(minutes))"
            return FormattedTime(number: number, unit: minutes == 1 ? "minute" : "minutes")
        }
        formatter.maximumFractionDigits = 1
        let rounded = (hours * 10).rounded() / 10
        let number = formatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
        return FormattedTime(number: number, unit: rounded == 1 ? "hour" : "hours")
    }

    var perDay: FormattedTime { Self.format(hours: hoursPerDay) }
    var perWeek: FormattedTime { Self.format(hours: hoursPerWeek) }

    /// The one plain sentence (FR-27, design principle 4): a number, no judgement.
    /// "During work, that could add up to about 2.1 hours a day, 10.7 hours a week on your phone."
    var sentence: String {
        "During work, that could add up to about \(perDay.text) a day, \(perWeek.text) a week on your phone."
    }
}

/// FR-28: the focus and break lengths suggested from the phone answers. The rule, from #26:
/// more than 5 pickups an hour → 20 / 5, 3–5 → 25 / 5 (the Pomodoro classic), 1–2 → 30 / 5.
/// The long break is always 15 minutes and a set is always 4 rounds. Fewer pickups means longer
/// stretches come naturally; more pickups get shorter stretches that are easier to finish.
struct SuggestedLengths: Equatable, Sendable {
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var longBreakMinutes: Int
    var roundsPerSet: Int

    static let longBreakMinutes = SettingsStore.defaultTimerMinutes.longBreak
    static let roundsPerSet = SettingsStore.defaultTimerMinutes.rounds

    /// The Settings defaults (30 / 5 / 15 · 4), what a skipped onboarding leaves in place (#30).
    static let defaults = SuggestedLengths(
        focusMinutes: SettingsStore.defaultTimerMinutes.focus,
        shortBreakMinutes: SettingsStore.defaultTimerMinutes.shortBreak,
        longBreakMinutes: longBreakMinutes,
        roundsPerSet: roundsPerSet
    )

    static func suggest(pickupsPerHour: Int) -> SuggestedLengths {
        let focus: Int
        switch pickupsPerHour {
        case ..<3: focus = 30
        case 3...5: focus = 25
        default: focus = 20
        }
        return SuggestedLengths(focusMinutes: focus, shortBreakMinutes: 5, longBreakMinutes: longBreakMinutes, roundsPerSet: roundsPerSet)
    }

    static func suggest(for option: PhonePickupOption) -> SuggestedLengths {
        suggest(pickupsPerHour: option.pickupsPerHour)
    }
}
