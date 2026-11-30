import Foundation
import Testing
@testable import Pinfocus

@MainActor
struct OnboardingFlowTests {
    /// Counts what the flow asked the app to do.
    @MainActor
    private final class Recorder {
        var pinsPlaced = 0
        var chipHighlights = 0
        var focusStarts = 0
        var dismissals = 0

        var actions: OnboardingFlow.Actions {
            OnboardingFlow.Actions(
                placeFirstPin: { self.pinsPlaced += 1 },
                highlightChip: { self.chipHighlights += 1 },
                startFocus: { self.focusStarts += 1 },
                dismiss: { self.dismissals += 1 }
            )
        }
    }

    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test func startsOnWelcomeWithTheStoredAnswers() {
        let settings = makeSettings()
        let flow = OnboardingFlow(settings: settings)
        #expect(flow.step == .welcome)
        #expect(flow.pickupOption == .sometimes)
        #expect(flow.minutesPerPickup == 4)
        #expect(flow.workHoursPerDay == 8)
        #expect(flow.lengths == SuggestedLengths.suggest(for: .sometimes))
        #expect(!flow.canGoBack)
        #expect(!flow.canSkip)
    }

    @Test func walksForwardAndBack() {
        let flow = OnboardingFlow(settings: makeSettings())
        flow.goForward()
        #expect(flow.step == .phoneCheck)
        #expect(flow.canGoBack)
        #expect(flow.canSkip)
        flow.goForward()
        #expect(flow.step == .phoneTime)
        #expect(flow.canSkip)
        flow.goForward()
        #expect(flow.step == .result)
        #expect(!flow.canSkip, "The result step has Back and Use these only")
        flow.goBack()
        flow.goBack()
        flow.goBack()
        #expect(flow.step == .welcome)
        flow.goBack()
        #expect(flow.step == .welcome)
    }

    @Test func skipLeavesDefaultsPlacesThePinAndFinishes() {
        let settings = makeSettings()
        let recorder = Recorder()
        let flow = OnboardingFlow(settings: settings, actions: recorder.actions)
        flow.goForward()
        flow.pickupOption = .constantly
        flow.skip()

        #expect(settings.hasCompletedOnboarding)
        #expect(settings.focusMinutes == 30, "Skip leaves the defaults")
        #expect(settings.phonePickupsPerHour == 4, "Skip stores nothing")
        #expect(recorder.pinsPlaced == 1)
        #expect(recorder.chipHighlights == 0)
        #expect(recorder.focusStarts == 0)
        #expect(recorder.dismissals == 1)
        #expect(flow.isFinished)

        flow.skip()
        #expect(recorder.dismissals == 1, "A second skip is ignored")
    }

    @Test func useTheseStoresAnswersAndLengthsThenShowsThePin() {
        let settings = makeSettings()
        let recorder = Recorder()
        let flow = OnboardingFlow(settings: settings, actions: recorder.actions)
        flow.goForward()
        flow.pickupOption = .often
        flow.goForward()
        flow.minutesPerPickup = 10
        flow.workHoursPerDay = 6
        flow.goForward()
        #expect(flow.step == .result)
        #expect(flow.lengths.focusMinutes == 20)
        #expect(flow.estimate.hoursPerDay == 8)

        flow.goForward()
        #expect(flow.step == .placePin)
        #expect(settings.phonePickupsPerHour == 8)
        #expect(settings.minutesPerPickup == 10)
        #expect(settings.workHoursPerDay == 6)
        #expect(settings.focusMinutes == 20)
        #expect(settings.shortBreakMinutes == 5)
        #expect(settings.longBreakMinutes == 15)
        #expect(settings.roundsPerSet == 4)
        #expect(recorder.pinsPlaced == 1)
        #expect(recorder.chipHighlights == 1)
        #expect(!settings.hasCompletedOnboarding, "Not done until Start first focus or a close")
    }

    @Test func editedLengthsAreStoredAsEdited() {
        let settings = makeSettings()
        let flow = OnboardingFlow(settings: settings)
        flow.goForward()
        flow.goForward()
        flow.goForward()
        flow.lengths.focusMinutes = 45
        flow.lengths.shortBreakMinutes = 10
        flow.useSuggestedLengths()
        #expect(settings.focusMinutes == 45)
        #expect(settings.shortBreakMinutes == 10)
    }

    @Test func aNewAnswerRefreshesTheSuggestionUnlessEdited() {
        let flow = OnboardingFlow(settings: makeSettings())
        flow.pickupOption = .rarely
        #expect(flow.lengths.focusMinutes == 30)
        flow.pickupOption = .constantly
        #expect(flow.lengths.focusMinutes == 20)

        flow.lengths.focusMinutes = 50
        flow.pickupOption = .sometimes
        #expect(flow.lengths.focusMinutes == 50, "A hand-edited length survives a changed answer")
    }

    @Test func startFirstFocusFinishesAndStartsTheTimer() {
        let settings = makeSettings()
        let recorder = Recorder()
        let flow = OnboardingFlow(settings: settings, actions: recorder.actions)
        for _ in 0..<4 { flow.goForward() }
        #expect(flow.step == .placePin)
        flow.goForward()
        #expect(settings.hasCompletedOnboarding)
        #expect(recorder.focusStarts == 1)
        #expect(recorder.dismissals == 1)
        #expect(recorder.pinsPlaced == 2, "Once on step 5, once on finish; the app ignores the repeat")

        flow.windowDidClose()
        #expect(recorder.pinsPlaced == 2, "The close after finishing is not a skip")
    }

    @Test func closingTheWindowCountsAsSkip() {
        let settings = makeSettings()
        let recorder = Recorder()
        let flow = OnboardingFlow(settings: settings, actions: recorder.actions)
        flow.windowDidClose()
        #expect(settings.hasCompletedOnboarding)
        #expect(recorder.pinsPlaced == 1)
        #expect(recorder.dismissals == 0, "The window is already closing")
    }

    @Test func reRunComesUpPreFilledAndClamped() {
        let settings = makeSettings()
        settings.phonePickupsPerHour = 12
        settings.minutesPerPickup = 40
        settings.workHoursPerDay = 1
        settings.hasCompletedOnboarding = true
        let flow = OnboardingFlow(settings: settings)
        #expect(flow.pickupOption == .constantly)
        #expect(flow.minutesPerPickup == 15)
        #expect(flow.workHoursPerDay == 2)
        #expect(flow.lengths.focusMinutes == 20)
    }
}
