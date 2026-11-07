import AppKit
import Testing
@testable import Pinfocus

@MainActor
struct OnboardingWindowControllerTests {
    private func makeSettings() -> SettingsStore {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SettingsStore(userDefaults: defaults)
    }

    @Test func windowMatchesTheScreens() throws {
        let settings = makeSettings()
        let controller = OnboardingWindowController(flow: OnboardingFlow(settings: settings), settings: settings)
        defer { controller.close() }
        let window = try #require(controller.window)
        #expect(window.contentView?.frame.size == OnboardingView.size)
        #expect(window.styleMask.contains(.closable))
        #expect(!window.styleMask.contains(.resizable))
        #expect(!window.styleMask.contains(.miniaturizable))
        #expect(window.titleVisibility == .hidden)
        #expect(window.title == "Welcome to Pinfocus", "VoiceOver still gets a window name")
        #expect(window.isExcludedFromWindowsMenu)
    }

    @Test func closingTheWindowSkipsAndReleasesIt() {
        let settings = makeSettings()
        var pinsPlaced = 0
        let onboarding = OnboardingController(
            settings: settings,
            actions: OnboardingFlow.Actions(placeFirstPin: { pinsPlaced += 1 })
        )
        #expect(onboarding.presentIfNeeded())
        #expect(onboarding.isPresented)
        let first = onboarding.windowController

        onboarding.present()
        #expect(onboarding.windowController === first, "A second present brings the same window forward")

        first?.close()
        #expect(settings.hasCompletedOnboarding)
        #expect(pinsPlaced == 1)
        #expect(!onboarding.isPresented)
        #expect(onboarding.windowController == nil)
    }

    @Test func stepsAreAnnouncedWithTheirPosition() {
        let phoneCheck = OnboardingWindowController.announcement(for: .phoneCheck)
        #expect(phoneCheck == "How many times an hour do you pick up your phone?, Step 2 of 5")
        #expect(OnboardingWindowController.announcement(for: .placePin) == "Your first pin is on screen, Step 5 of 5")
    }

    @Test func doesNotPresentOnceCompleted() {
        let settings = makeSettings()
        settings.hasCompletedOnboarding = true
        let onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        #expect(!onboarding.presentIfNeeded())
        #expect(!onboarding.isPresented)
    }

    @Test func dismissFromTheFlowClosesTheWindow() throws {
        let settings = makeSettings()
        var focusStarts = 0
        let onboarding = OnboardingController(
            settings: settings,
            actions: OnboardingFlow.Actions(startFocus: { focusStarts += 1 })
        )
        onboarding.present()
        let flow = try #require(onboarding.windowController?.flow)
        for _ in 0..<5 { flow.goForward() }
        #expect(focusStarts == 1)
        #expect(!onboarding.isPresented)
        #expect(settings.hasCompletedOnboarding)
    }

    @Test func reRunStartsFromTheStoredAnswers() {
        let settings = makeSettings()
        settings.hasCompletedOnboarding = true
        settings.phonePickupsPerHour = 2
        let onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions())
        onboarding.present()
        defer { onboarding.windowController?.close() }
        #expect(onboarding.windowController?.flow.pickupOption == .rarely)
        #expect(onboarding.windowController?.flow.step == .welcome)
    }
}
