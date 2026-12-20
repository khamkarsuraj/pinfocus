import Foundation
import Testing
@testable import Pinfocus

struct PhoneTimeEstimateTests {
    @Test func formulaMatchesTheScreensExample() {
        // "3–5" (4) pickups × 4 minutes × 8 hours = 128 minutes a day; the screen rounds it to 2 and 11.
        let estimate = PhoneTimeEstimate(pickupsPerHour: 4, minutesPerPickup: 4, workHoursPerDay: 8)
        #expect(abs(estimate.hoursPerDay - 2.1333) < 0.001)
        #expect(abs(estimate.hoursPerWeek - 10.6667) < 0.001)
        #expect(estimate.perDay == .init(number: "2.1", unit: "hours"))
        #expect(estimate.perWeek == .init(number: "10.7", unit: "hours"))
        #expect(estimate.sentence == "During work, that could add up to about 2.1 hours a day, 10.7 hours a week on your phone.")
    }

    @Test func zeroPickupsIsZeroMinutes() {
        let estimate = PhoneTimeEstimate(pickupsPerHour: 0, minutesPerPickup: 5, workHoursPerDay: 8)
        #expect(estimate.hoursPerDay == 0)
        #expect(estimate.perDay == .init(number: "0", unit: "minutes"))
        #expect(estimate.perWeek == .init(number: "0", unit: "minutes"))
    }

    @Test func twelveHourDayAtTheTop() {
        let estimate = PhoneTimeEstimate(pickupsPerHour: 12, minutesPerPickup: 15, workHoursPerDay: 12)
        #expect(estimate.hoursPerDay == 36)
        #expect(estimate.perDay.text == "36 hours")
        #expect(estimate.perWeek.text == "180 hours")
    }

    @Test func negativeInputsAreTreatedAsZero() {
        let estimate = PhoneTimeEstimate(pickupsPerHour: -3, minutesPerPickup: 4, workHoursPerDay: 8)
        #expect(estimate.hoursPerDay == 0)
    }

    @Test func underAnHourReadsInMinutes() {
        #expect(PhoneTimeEstimate.format(hours: 0.75, locale: Locale(identifier: "en_US")).text == "45 minutes")
        #expect(PhoneTimeEstimate.format(hours: 1.0 / 60, locale: Locale(identifier: "en_US")).text == "1 minute")
        #expect(PhoneTimeEstimate.format(hours: 0.99, locale: Locale(identifier: "en_US")).text == "59 minutes")
    }

    @Test func hoursDropTheZeroDecimalAndUseTheSingular() {
        let en = Locale(identifier: "en_US")
        #expect(PhoneTimeEstimate.format(hours: 1, locale: en).text == "1 hour")
        #expect(PhoneTimeEstimate.format(hours: 1.04, locale: en).text == "1 hour")
        #expect(PhoneTimeEstimate.format(hours: 1.5, locale: en).text == "1.5 hours")
        #expect(PhoneTimeEstimate.format(hours: 11.96, locale: en).text == "12 hours")
        #expect(PhoneTimeEstimate.format(hours: 2.05, locale: en).text == "2.1 hours")
    }

    @Test func numbersFollowTheLocale() {
        #expect(PhoneTimeEstimate.format(hours: 2.1, locale: Locale(identifier: "de_DE")).number == "2,1")
        #expect(PhoneTimeEstimate.format(hours: 2.1, locale: Locale(identifier: "en_US")).number == "2.1")
    }

    // MARK: Options

    @Test func optionsStandForTheirRanges() {
        #expect(PhonePickupOption.allCases.map(\.rangeText) == ["1–2", "3–5", "6–10", "10+"])
        #expect(PhonePickupOption.allCases.map(\.pickupsPerHour) == [2, 4, 8, 12])
        #expect(PhonePickupOption.matching(pickupsPerHour: 0) == .rarely)
        #expect(PhonePickupOption.matching(pickupsPerHour: 2) == .rarely)
        #expect(PhonePickupOption.matching(pickupsPerHour: 3) == .sometimes)
        #expect(PhonePickupOption.matching(pickupsPerHour: 5) == .sometimes)
        #expect(PhonePickupOption.matching(pickupsPerHour: 6) == .often)
        #expect(PhonePickupOption.matching(pickupsPerHour: 10) == .often)
        #expect(PhonePickupOption.matching(pickupsPerHour: 11) == .constantly)
        #expect(PhonePickupOption.matching(pickupsPerHour: 40) == .constantly)
    }

    @Test func storedAnswersRoundTripThroughTheirOption() {
        for option in PhonePickupOption.allCases {
            #expect(PhonePickupOption.matching(pickupsPerHour: option.pickupsPerHour) == option)
        }
    }

    // MARK: Suggestion table (#26)

    @Test func suggestionTable() {
        let thirty = SuggestedLengths(focusMinutes: 30, shortBreakMinutes: 5, longBreakMinutes: 15, roundsPerSet: 4)
        let twentyFive = SuggestedLengths(focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15, roundsPerSet: 4)
        let twenty = SuggestedLengths(focusMinutes: 20, shortBreakMinutes: 5, longBreakMinutes: 15, roundsPerSet: 4)
        #expect(SuggestedLengths.suggest(for: .rarely) == thirty)
        #expect(SuggestedLengths.suggest(for: .rarely) == .defaults)
        #expect(SuggestedLengths.suggest(for: .sometimes) == twentyFive)
        #expect(SuggestedLengths.suggest(for: .often) == twenty)
        #expect(SuggestedLengths.suggest(for: .constantly).focusMinutes == 20)
        // Edges of the raw rule.
        #expect(SuggestedLengths.suggest(pickupsPerHour: 0).focusMinutes == 30)
        #expect(SuggestedLengths.suggest(pickupsPerHour: 3).focusMinutes == 25)
        #expect(SuggestedLengths.suggest(pickupsPerHour: 5).focusMinutes == 25)
        #expect(SuggestedLengths.suggest(pickupsPerHour: 6).focusMinutes == 20)
    }

    @Test func defaultsMatchTheSettingsDefaults() {
        #expect(SuggestedLengths.defaults.focusMinutes == SettingsStore.defaultTimerMinutes.focus)
        #expect(SuggestedLengths.defaults.shortBreakMinutes == SettingsStore.defaultTimerMinutes.shortBreak)
        #expect(SuggestedLengths.defaults.longBreakMinutes == SettingsStore.defaultTimerMinutes.longBreak)
        #expect(SuggestedLengths.defaults.roundsPerSet == SettingsStore.defaultTimerMinutes.rounds)
    }

    // MARK: Copy (design principle 4)

    /// Words that turn a number into a verdict. None of them belong in the flow.
    private static let evaluativeWords = ["wasted", "waste", "only", "bad", "guilt", "too much", "should", "lost", "addict", "shame"]

    @Test func copyHasNoEvaluativeWords() {
        let estimate = PhoneTimeEstimate(pickupsPerHour: 12, minutesPerPickup: 15, workHoursPerDay: 12)
        for text in OnboardingCopy.all + [estimate.sentence] {
            for word in Self.evaluativeWords {
                #expect(!text.lowercased().contains(word), "\"\(text)\" contains \"\(word)\"")
            }
        }
    }

    @Test func stepsAreNumberedForVoiceOver() {
        #expect(OnboardingStep.welcome.progressText == "Step 1 of 5")
        #expect(OnboardingStep.placePin.progressText == "Step 5 of 5")
    }
}
