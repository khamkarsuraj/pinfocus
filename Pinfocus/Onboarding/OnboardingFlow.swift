import Combine
import Foundation

/// The five screens of the first-launch flow (Screens › Onboarding), in order.
enum OnboardingStep: Int, CaseIterable, Comparable, Sendable {
    case welcome
    case phoneCheck
    case phoneTime
    case result
    case placePin

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// "Step 2 of 5" for the dots.
    var progressText: String { "Step \(rawValue + 1) of \(OnboardingStep.allCases.count)" }
}

/// Every string the flow shows, in one place so the tone can be checked (design principle 4: plain
/// information, never a guilt message) and swapped for a String Catalog later.
enum OnboardingCopy {
    static let welcomeTitle = "Welcome to Pinfocus"
    static let welcomeBody = "A Pomodoro timer that stays on your screen as a small pin or a chip in the menu bar, "
        + "so you can see it without ever switching windows."

    static let phoneCheckTitle = "How many times an hour do you pick up your phone?"
    static let phoneCheckSubtitle = "A rough guess is fine. This stays on your Mac."
    static let phoneCheckGroupLabel = "Pickups an hour"

    static let phoneTimeTitle = "Two more quick ones"
    static let minutesPerCheckQuestion = "About how long is each check?"
    static let workHoursQuestion = "How many hours do you work a day?"

    static let resultLead = "During work, that could add up to about"
    static let resultTrail = "on your phone. Here’s a rhythm that fits that."
    static let perDay = "a day"
    static let perWeek = "a week"
    static let focusLabel = "Focus"
    static let shortBreakLabel = "Short break"
    static let longBreakLabel = "Long break"
    static let longBreakDetail = "after \(SuggestedLengths.roundsPerSet) rounds"
    /// Why the suggested focus gets shorter as pickups go up (`SuggestedLengths.suggest`).
    static let resultWhy = "More phone pickups mean a shorter focus, so each round feels within reach."
    static let resultFootnote = "You can change these any time in Settings › Timer."

    static let placePinTitle = "Your first pin is on screen"
    static let placePinBody = "Drag it anywhere. The chip in your menu bar shows the same timer."
    /// Added when more than one display is connected (all-displays default, #14).
    static let placePinEveryDisplay = "It’s on every display. Prefer one screen? Turn off All displays in the menu bar."
    static let dragHint = "Drag to move"

    static let back = "Back"
    static let skip = "Skip"
    static let skipHint = "Keeps the standard 30, 5 and 15 minute lengths and places the pin"
    static let `continue` = "Continue"
    static let useThese = "Use these"
    static let startFirstFocus = "Start first focus"

    /// Everything above, for the tone test.
    static let all: [String] = [
        welcomeTitle, welcomeBody, phoneCheckTitle, phoneCheckSubtitle, phoneCheckGroupLabel,
        phoneTimeTitle, minutesPerCheckQuestion, workHoursQuestion,
        resultLead, resultTrail, perDay, perWeek, focusLabel, shortBreakLabel, longBreakLabel, longBreakDetail, resultWhy, resultFootnote,
        placePinTitle, placePinBody, placePinEveryDisplay, dragHint,
        back, skip, skipHint, `continue`, useThese, startFirstFocus,
    ]
}

/// State and actions of the onboarding flow (FR-26 to FR-29), independent of the window that shows it.
///
/// Answers are kept here while the user moves back and forth and written to `SettingsStore` only when
/// the user taps "Use these" on the result step (#30: the suggestion never replaces the 30 / 5 / 15
/// defaults on its own). Skipping, or closing the window, marks onboarding complete and places the pin
/// without touching any setting. The three closures in `Actions` are what the app does on the user's
/// behalf; tests pass counters.
@MainActor
final class OnboardingFlow: ObservableObject {
    struct Actions {
        /// Shows the pins if they are not up yet (step 5 and skip). Idempotent.
        var placeFirstPin: @MainActor () -> Void = {}
        /// Draws attention to the menu bar chip (step 5).
        var highlightChip: @MainActor () -> Void = {}
        /// "Start first focus".
        var startFocus: @MainActor () -> Void = {}
        /// Closes the window once the flow has finished or been skipped.
        var dismiss: @MainActor () -> Void = {}
    }

    static let minutesPerPickupRange = 1...15
    static let workHoursRange = 2...12

    @Published private(set) var step: OnboardingStep = .welcome
    @Published var pickupOption: PhonePickupOption {
        didSet { refreshSuggestionIfUntouched() }
    }
    @Published var minutesPerPickup: Int
    @Published var workHoursPerDay: Int
    /// The suggested lengths, editable on the result step.
    @Published var lengths: SuggestedLengths
    /// Set once the flow has ended, so a window close after "Start first focus" is not a second skip.
    private(set) var isFinished = false

    private let settings: SettingsStore
    private var actions: Actions
    private var suggestion: SuggestedLengths

    /// Starts from the stored answers, so a re-run (FR-30) comes up pre-filled.
    init(settings: SettingsStore, actions: Actions = Actions()) {
        self.settings = settings
        self.actions = actions
        let option = PhonePickupOption.matching(pickupsPerHour: settings.phonePickupsPerHour)
        pickupOption = option
        minutesPerPickup = settings.minutesPerPickup.clamped(to: Self.minutesPerPickupRange)
        workHoursPerDay = settings.workHoursPerDay.clamped(to: Self.workHoursRange)
        suggestion = SuggestedLengths.suggest(for: option)
        lengths = suggestion
    }

    // MARK: - Derived

    var estimate: PhoneTimeEstimate {
        PhoneTimeEstimate(pickupsPerHour: pickupOption.pickupsPerHour, minutesPerPickup: minutesPerPickup, workHoursPerDay: workHoursPerDay)
    }

    /// Back is available from step 2 on.
    var canGoBack: Bool { step != .welcome }

    /// Skip shows on the two question steps (Screens › Onboarding: not on Welcome, Result or Place pin).
    var canSkip: Bool { step == .phoneCheck || step == .phoneTime }

    // MARK: - Navigation

    func goForward() {
        switch step {
        case .welcome: step = .phoneCheck
        case .phoneCheck: step = .phoneTime
        case .phoneTime: step = .result
        case .result: useSuggestedLengths()
        case .placePin: finish()
        }
    }

    func goBack() {
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    /// Leaves every setting as it is, places the pin and marks onboarding done (#25).
    func skip() {
        guard !isFinished else { return }
        complete()
        actions.dismiss()
    }

    /// "Use these": stores the answers and the lengths, then moves on to the pin step (FR-28).
    func useSuggestedLengths() {
        settings.phonePickupsPerHour = pickupOption.pickupsPerHour
        settings.minutesPerPickup = minutesPerPickup
        settings.workHoursPerDay = workHoursPerDay
        settings.focusMinutes = lengths.focusMinutes
        settings.shortBreakMinutes = lengths.shortBreakMinutes
        settings.longBreakMinutes = lengths.longBreakMinutes
        settings.roundsPerSet = lengths.roundsPerSet
        step = .placePin
        actions.placeFirstPin()
        actions.highlightChip()
    }

    /// "Start first focus": the flow is over and the timer starts (FR-29).
    func finish() {
        guard !isFinished else { return }
        complete()
        actions.startFocus()
        actions.dismiss()
    }

    /// The window was closed by its close button: the same as Skip, without dismissing again.
    func windowDidClose() {
        guard !isFinished else { return }
        complete()
    }

    private func complete() {
        isFinished = true
        actions.placeFirstPin()
        settings.hasCompletedOnboarding = true
    }

    /// A new answer brings a new suggestion unless the user already edited the lengths by hand.
    private func refreshSuggestionIfUntouched() {
        let next = SuggestedLengths.suggest(for: pickupOption)
        if lengths == suggestion {
            lengths = next
        }
        suggestion = next
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
