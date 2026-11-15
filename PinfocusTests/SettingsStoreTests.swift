import Combine
import CoreGraphics
import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

@MainActor
struct SettingsStoreTests {
    /// Fresh, isolated defaults per test so nothing leaks into `UserDefaults.standard`.
    private func makeDefaults() -> UserDefaults {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func defaultsMatchPRD() {
        let store = SettingsStore(userDefaults: makeDefaults())
        #expect(store.focusMinutes == 25)
        #expect(store.shortBreakMinutes == 5)
        #expect(store.longBreakMinutes == 15)
        #expect(store.roundsPerSet == 4)
        #expect(store.autoStartNextPhase == false)

        #expect(store.pinsVisible == true)
        #expect(store.showOnAllDisplays == true)
        #expect(store.pinSize == .regular)
        #expect(store.pinOpacity == 1.0)
        #expect(store.pinPositions.isEmpty)
        #expect(store.enabledDisplays.isEmpty)
        #expect(store.singlePinDisplay == nil)

        #expect(store.menuBarOnly == false)
        #expect(store.showDockIcon == true)
        #expect(store.accentColorMode == .systemAccent)
        #expect(store.themeColor == "#007AFF")

        #expect(store.focusEndSound == .bell)
        #expect(store.breakEndSound == .chime)
        #expect(store.volume == 0.7)
        #expect(store.muted == false)
        #expect(store.tickEnabled == false)
        #expect(store.tickSeconds == .ten)
        #expect(store.respectDoNotDisturb == true)
        #expect(store.pointerCountdownEnabled == true)
        #expect(store.pointerCountdownSeconds == .five)

        #expect(store.launchAtLogin == false)
        #expect(store.hasCompletedOnboarding == false)
        #expect(store.phonePickupsPerHour == 4)
        #expect(store.minutesPerPickup == 4)
        #expect(store.workHoursPerDay == 8)

        #expect(store.syncEnabled == false)
        #expect(store.syncReminderFrequency == .once)
        #expect(store.syncEnabledDevices.isEmpty)
        #expect(store.syncFollowsOtherMacs == true)

        #expect(store.lastSettingsTab == .general)
    }

    @Test func defaultsComeFromRegistrationNotFromStorage() {
        // The registration domain is process-wide, so the test host has already registered.
        // What we can verify: a fresh suite reads the defaults while nothing was written to it.
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        SettingsStore.registerDefaults(in: defaults)
        #expect(defaults.integer(forKey: SettingsStore.Keys.focusMinutes) == 25)
        #expect(defaults.bool(forKey: SettingsStore.Keys.respectDoNotDisturb) == true)
        #expect(defaults.persistentDomain(forName: suite)?[SettingsStore.Keys.focusMinutes] == nil)

        let store = SettingsStore(userDefaults: defaults)
        #expect(store.focusMinutes == 25)
        #expect(defaults.persistentDomain(forName: suite)?[SettingsStore.Keys.focusMinutes] == nil)
    }

    @Test func everyKeyHasARegisteredDefault() {
        #expect(Set(SettingsStore.Keys.all) == Set(SettingsStore.defaults.keys))
        #expect(SettingsStore.Keys.all.count == Set(SettingsStore.Keys.all).count)
    }

    @Test func threeWayChoiceReadsAndWritesTheSwitchAndTheLength() {
        let store = SettingsStore(userDefaults: makeDefaults())
        #expect(store.tickChoice == .off)
        #expect(store.pointerCountdownChoice == .five)

        store.tickChoice = .five
        #expect(store.tickEnabled)
        #expect(store.tickSeconds == .five)
        store.tickChoice = .off
        #expect(!store.tickEnabled)
        #expect(store.tickSeconds == .five) // kept for the next time it is on

        store.pointerCountdownChoice = .ten
        #expect(store.pointerCountdownEnabled)
        #expect(store.pointerCountdownSeconds == .ten)
        store.pointerCountdownChoice = .off
        #expect(!store.pointerCountdownEnabled)
        #expect(store.pointerCountdownChoice == .off)

        #expect(CountdownChoice.allCases.map(\.shortName) == ["Off", "5 sec", "10 sec"])
        #expect(CountdownChoice.allCases.map(\.spokenName) == ["Off", "5 seconds", "10 seconds"])
    }

    @Test func aTickSwitchedOnBeforeTheChoiceExistedReadsAsTenSeconds() {
        let defaults = makeDefaults()
        defaults.set(true, forKey: SettingsStore.Keys.tickEnabled)
        #expect(SettingsStore(userDefaults: defaults).tickChoice == .ten)
    }

    @Test func roundTripsTheCountdownLengthsAndIgnoresUnknownOnes() {
        let defaults = makeDefaults()
        let store = SettingsStore(userDefaults: defaults)
        store.tickSeconds = .five
        store.pointerCountdownSeconds = .ten
        let reloaded = SettingsStore(userDefaults: defaults)
        #expect(reloaded.tickSeconds == .five)
        #expect(reloaded.pointerCountdownSeconds == .ten)

        // A value the app never writes falls back to the default.
        defaults.set(7, forKey: SettingsStore.Keys.tickSeconds)
        defaults.set(0, forKey: SettingsStore.Keys.pointerCountdownSeconds)
        let fallback = SettingsStore(userDefaults: defaults)
        #expect(fallback.tickSeconds == .ten)
        #expect(fallback.pointerCountdownSeconds == .five)
    }

    @Test func roundTripsEveryProperty() {
        let defaults = makeDefaults()
        let store = SettingsStore(userDefaults: defaults)

        store.focusMinutes = 50
        store.shortBreakMinutes = 10
        store.longBreakMinutes = 30
        store.roundsPerSet = 3
        store.autoStartNextPhase = true

        store.pinsVisible = false
        store.showOnAllDisplays = false
        store.pinSize = .compact
        store.pinOpacity = 0.4
        store.pinPositions = [1: CGPoint(x: 10, y: 20), 2: CGPoint(x: 30.5, y: 40.25)]
        store.enabledDisplays = [1, 2]

        store.menuBarOnly = true
        store.showDockIcon = false
        store.accentColorMode = .theme
        store.themeColor = "#FF8800"

        store.focusEndSound = .singingBowl
        store.breakEndSound = .none
        store.volume = 0.25
        store.muted = true
        store.tickEnabled = true
        store.respectDoNotDisturb = false
        store.pointerCountdownEnabled = false

        store.launchAtLogin = true
        store.hasCompletedOnboarding = true
        store.phonePickupsPerHour = 7
        store.minutesPerPickup = 2
        store.workHoursPerDay = 6

        store.lastSettingsTab = .sounds

        // A second store over the same defaults must see every value.
        let reloaded = SettingsStore(userDefaults: defaults)
        #expect(reloaded.focusMinutes == 50)
        #expect(reloaded.shortBreakMinutes == 10)
        #expect(reloaded.longBreakMinutes == 30)
        #expect(reloaded.roundsPerSet == 3)
        #expect(reloaded.autoStartNextPhase == true)

        #expect(reloaded.pinsVisible == false)
        #expect(reloaded.showOnAllDisplays == false)
        #expect(reloaded.pinSize == .compact)
        #expect(reloaded.pinOpacity == 0.4)
        #expect(reloaded.pinPositions == [1: CGPoint(x: 10, y: 20), 2: CGPoint(x: 30.5, y: 40.25)])
        #expect(reloaded.enabledDisplays == [1, 2])

        #expect(reloaded.menuBarOnly == true)
        #expect(reloaded.showDockIcon == false)
        #expect(reloaded.accentColorMode == .theme)
        #expect(reloaded.themeColor == "#FF8800")

        #expect(reloaded.focusEndSound == .singingBowl)
        #expect(reloaded.breakEndSound == SoundChoice.none)
        #expect(reloaded.volume == 0.25)
        #expect(reloaded.muted == true)
        #expect(reloaded.tickEnabled == true)
        #expect(reloaded.respectDoNotDisturb == false)
        #expect(reloaded.pointerCountdownEnabled == false)

        #expect(reloaded.launchAtLogin == true)
        #expect(reloaded.hasCompletedOnboarding == true)
        #expect(reloaded.phonePickupsPerHour == 7)
        #expect(reloaded.minutesPerPickup == 2)
        #expect(reloaded.workHoursPerDay == 6)

        #expect(reloaded.lastSettingsTab == .sounds)
    }

    @Test func singlePinDisplayRoundTripsAndClearsBackToTheMainDisplay() {
        let defaults = makeDefaults()
        let store = SettingsStore(userDefaults: defaults)
        store.singlePinDisplay = 7
        #expect(SettingsStore(userDefaults: defaults).singlePinDisplay == 7)
        store.singlePinDisplay = nil
        #expect(SettingsStore(userDefaults: defaults).singlePinDisplay == nil)
    }

    @Test func restoreTimerDefaultsResetsTheFourValuesOnly() {
        let store = SettingsStore(userDefaults: makeDefaults())
        #expect(store.timerIsAtDefaults)
        store.focusMinutes = 50
        store.shortBreakMinutes = 10
        store.longBreakMinutes = 30
        store.roundsPerSet = 2
        store.autoStartNextPhase = true
        #expect(!store.timerIsAtDefaults)

        store.restoreTimerDefaults()
        #expect(store.timerIsAtDefaults)
        #expect(store.focusMinutes == 25)
        #expect(store.shortBreakMinutes == 5)
        #expect(store.longBreakMinutes == 15)
        #expect(store.roundsPerSet == 4)
        #expect(store.autoStartNextPhase == true)
    }

    @Test func unknownEnumRawValueFallsBackToDefault() {
        let defaults = makeDefaults()
        defaults.set("laser", forKey: SettingsStore.Keys.pinSize)
        defaults.set("kazoo", forKey: SettingsStore.Keys.focusEndSound)
        let store = SettingsStore(userDefaults: defaults)
        #expect(store.pinSize == .regular)
        #expect(store.focusEndSound == .bell)
    }

    @Test func timerConfigurationReflectsSettings() {
        let store = SettingsStore(userDefaults: makeDefaults())
        #expect(store.timerConfiguration == .default)
        store.focusMinutes = 45
        store.roundsPerSet = 2
        #expect(store.timerConfiguration.focusDuration == 45 * 60)
        #expect(store.timerConfiguration.roundsPerSet == 2)
    }

    @Test func timerConfigurationPublisherEmitsOnChange() {
        let store = SettingsStore(userDefaults: makeDefaults())
        var received: [TimerConfiguration] = []
        let cancellable = store.timerConfigurationPublisher.sink { received.append($0) }
        store.longBreakMinutes = 20
        store.longBreakMinutes = 20 // duplicate, filtered
        #expect(received.count == 2)
        var expected = TimerConfiguration.default
        expected.longBreakDuration = 20 * 60
        #expect(received.first == .default)
        #expect(received.last == expected)
        cancellable.cancel()
    }
}
