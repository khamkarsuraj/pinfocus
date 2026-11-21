import AppKit
import Combine
import Foundation
import PinfocusCore

/// Pin size options (FR-10, #88), smallest first. Point sizes live in `PinSize.dimensions` (PinView.swift).
enum PinSize: String, Codable, CaseIterable, Sendable {
    /// The time only: no ring, no subtitle, no hover controls.
    case mini
    case compact
    case regular
}

/// Where the ring and control colour comes from (FR-17). The menu bar chip is monochrome either way
/// (Screens › Menu bar chip states): the accent lives in the pins and the popover only.
enum AccentColorMode: String, Codable, CaseIterable, Sendable {
    case systemAccent
    case theme
}

/// Bundled sounds (FR-22). Files arrive in M4; the identifiers are fixed now so settings are stable.
enum SoundChoice: String, Codable, CaseIterable, Sendable {
    case bell
    case chime
    case singingBowl
    case none
}

/// Identifier of a display, from `NSScreen`'s `NSScreenNumber` device description key.
typealias DisplayID = UInt32

/// Everything the app persists, backed by `UserDefaults`. All local, no network (NFR Privacy).
///
/// Every property has a default registered at launch via `registerDefaults()`, so the app works
/// before onboarding or the Settings window exist. Controllers observe this one object.
@MainActor
final class SettingsStore: ObservableObject {
    enum Keys {
        // Timer
        static let focusMinutes = "timer.focusMinutes"
        static let shortBreakMinutes = "timer.shortBreakMinutes"
        static let longBreakMinutes = "timer.longBreakMinutes"
        static let roundsPerSet = "timer.roundsPerSet"
        static let autoStartNextPhase = "timer.autoStartNextPhase"
        // Pins
        static let pinsVisible = "pins.visible"
        static let showOnAllDisplays = "pins.showOnAllDisplays"
        static let pinSize = "pins.size"
        static let pinOpacity = "pins.opacity"
        static let pinPositions = "pins.positions"
        static let enabledDisplays = "pins.enabledDisplays"
        static let singlePinDisplay = "pins.singlePinDisplay"
        // Menu bar
        static let menuBarOnly = "menuBar.only"
        static let showDockIcon = "menuBar.showDockIcon"
        // Appearance
        static let accentColorMode = "appearance.accentColorMode"
        static let themeColor = "appearance.themeColor"
        // Sounds
        static let focusEndSound = "sounds.focusEnd"
        static let breakEndSound = "sounds.breakEnd"
        static let volume = "sounds.volume"
        static let muted = "sounds.muted"
        /// The tick's on/off switch. The key is from when the tick always covered 10 seconds; it is kept so
        /// the choice survives the update.
        static let tickEnabled = "sounds.tickLast10Seconds"
        static let tickSeconds = "sounds.tickSeconds"
        static let respectDoNotDisturb = "sounds.respectDoNotDisturb"
        // Pointer countdown (shown in Settings › Sounds, beside the tick)
        static let pointerCountdownEnabled = "pointer.countdown"
        static let pointerCountdownSeconds = "pointer.countdownSeconds"
        // General
        static let launchAtLogin = "general.launchAtLogin"
        static let hasCompletedOnboarding = "general.hasCompletedOnboarding"
        static let phonePickupsPerHour = "onboarding.phonePickupsPerHour"
        static let minutesPerPickup = "onboarding.minutesPerPickup"
        static let workHoursPerDay = "onboarding.workHoursPerDay"
        // Sync (#105)
        static let syncEnabled = "sync.enabled"
        static let syncReminderFrequency = "sync.reminderFrequency"
        static let syncEnabledDevices = "sync.enabledDevices"
        static let syncFollowsOtherMacs = "sync.followsOtherMacs"
        // Settings window
        static let lastSettingsTab = "settings.lastTab"

        /// Every key, for tests and for a future "reset all settings" action.
        static let all: [String] = [
            focusMinutes, shortBreakMinutes, longBreakMinutes, roundsPerSet, autoStartNextPhase,
            pinsVisible, showOnAllDisplays, pinSize, pinOpacity, pinPositions, enabledDisplays,
            singlePinDisplay, menuBarOnly, showDockIcon, accentColorMode, themeColor,
            focusEndSound, breakEndSound, volume, muted, tickEnabled, tickSeconds, respectDoNotDisturb,
            pointerCountdownEnabled, pointerCountdownSeconds,
            launchAtLogin, hasCompletedOnboarding, phonePickupsPerHour, minutesPerPickup, workHoursPerDay,
            syncEnabled, syncReminderFrequency, syncEnabledDevices, syncFollowsOtherMacs,
            lastSettingsTab,
        ]
    }

    /// Default values for every key. Single place to change a default.
    static let defaults: [String: Any] = [
        Keys.focusMinutes: defaultTimerMinutes.focus,
        Keys.shortBreakMinutes: defaultTimerMinutes.shortBreak,
        Keys.longBreakMinutes: defaultTimerMinutes.longBreak,
        Keys.roundsPerSet: defaultTimerMinutes.rounds,
        Keys.autoStartNextPhase: false,
        Keys.pinsVisible: true,
        // Decided in #14: pins show on every display by default. The product goal is the same timer
        // on every screen; users who want a clean desktop use menu-bar-only mode or "Hide pins", and
        // per-display off (FR-14) is a v1.1 refinement.
        Keys.showOnAllDisplays: true,
        Keys.pinSize: PinSize.regular.rawValue,
        Keys.pinOpacity: 1.0,
        Keys.pinPositions: Data(),
        Keys.enabledDisplays: Data(),
        Keys.singlePinDisplay: Data(),
        Keys.menuBarOnly: false,
        Keys.showDockIcon: true,
        Keys.accentColorMode: AccentColorMode.systemAccent.rawValue,
        // sRGB hex; the system blue accent. Used only when `accentColorMode == .theme`.
        Keys.themeColor: "#007AFF",
        Keys.focusEndSound: SoundChoice.bell.rawValue,
        Keys.breakEndSound: SoundChoice.chime.rawValue,
        Keys.volume: 0.7,
        Keys.muted: false,
        Keys.tickEnabled: false,
        Keys.tickSeconds: CountdownLength.ten.rawValue,
        Keys.respectDoNotDisturb: true,
        Keys.pointerCountdownEnabled: true,
        Keys.pointerCountdownSeconds: CountdownLength.five.rawValue,
        Keys.launchAtLogin: false,
        Keys.hasCompletedOnboarding: false,
        // Screens › Onboarding: "3–5" an hour, 4 minutes a check, an 8-hour day (about 2 hours a day).
        Keys.phonePickupsPerHour: 4,
        Keys.minutesPerPickup: 4,
        Keys.workHoursPerDay: 8,
        // Sync is opt-in (#102). A new device starts toggled off; this Mac follows other Macs by default.
        Keys.syncEnabled: false,
        Keys.syncReminderFrequency: ReminderFrequency.once.rawValue,
        Keys.syncEnabledDevices: Data(),
        Keys.syncFollowsOtherMacs: true,
        Keys.lastSettingsTab: SettingsTab.general.rawValue,
    ]

    let userDefaults: UserDefaults

    // MARK: Timer
    @Published var focusMinutes: Int { didSet { set(focusMinutes, Keys.focusMinutes) } }
    @Published var shortBreakMinutes: Int { didSet { set(shortBreakMinutes, Keys.shortBreakMinutes) } }
    @Published var longBreakMinutes: Int { didSet { set(longBreakMinutes, Keys.longBreakMinutes) } }
    @Published var roundsPerSet: Int { didSet { set(roundsPerSet, Keys.roundsPerSet) } }
    @Published var autoStartNextPhase: Bool { didSet { set(autoStartNextPhase, Keys.autoStartNextPhase) } }

    // MARK: Pins
    @Published var pinsVisible: Bool { didSet { set(pinsVisible, Keys.pinsVisible) } }
    @Published var showOnAllDisplays: Bool { didSet { set(showOnAllDisplays, Keys.showOnAllDisplays) } }
    @Published var pinSize: PinSize { didSet { set(pinSize.rawValue, Keys.pinSize) } }
    @Published var pinOpacity: Double { didSet { set(pinOpacity, Keys.pinOpacity) } }
    /// Where each display's pin sits, as a fraction of that display's `visibleFrame` (see `PinPlacement`).
    @Published var pinPositions: [DisplayID: CGPoint] { didSet { setCodable(pinPositions, Keys.pinPositions) } }
    @Published var enabledDisplays: Set<DisplayID> { didSet { setCodable(enabledDisplays, Keys.enabledDisplays) } }
    /// The display the single pin was dropped on while "Show on all displays" is off (#79). Nil means the
    /// main display: the pin then follows whichever display carries the menu bar.
    @Published var singlePinDisplay: DisplayID? { didSet { setCodable(singlePinDisplay, Keys.singlePinDisplay) } }

    // MARK: Menu bar
    @Published var menuBarOnly: Bool { didSet { set(menuBarOnly, Keys.menuBarOnly) } }
    @Published var showDockIcon: Bool { didSet { set(showDockIcon, Keys.showDockIcon) } }

    // MARK: Appearance
    @Published var accentColorMode: AccentColorMode { didSet { set(accentColorMode.rawValue, Keys.accentColorMode) } }
    /// sRGB colour as `#RRGGBB`; see `HexColor`.
    @Published var themeColor: String { didSet { set(themeColor, Keys.themeColor) } }

    // MARK: Sounds
    @Published var focusEndSound: SoundChoice { didSet { set(focusEndSound.rawValue, Keys.focusEndSound) } }
    @Published var breakEndSound: SoundChoice { didSet { set(breakEndSound.rawValue, Keys.breakEndSound) } }
    @Published var volume: Double { didSet { set(volume, Keys.volume) } }
    @Published var muted: Bool { didSet { set(muted, Keys.muted) } }
    @Published var tickEnabled: Bool { didSet { set(tickEnabled, Keys.tickEnabled) } }
    /// How long before the end of a phase the tick starts.
    @Published var tickSeconds: CountdownLength { didSet { set(tickSeconds.rawValue, Keys.tickSeconds) } }
    @Published var respectDoNotDisturb: Bool { didSet { set(respectDoNotDisturb, Keys.respectDoNotDisturb) } }

    // MARK: Pointer countdown
    /// "Break in 5" … 1 beside the pointer as a phase runs out (`PointerCountdownController`).
    @Published var pointerCountdownEnabled: Bool { didSet { set(pointerCountdownEnabled, Keys.pointerCountdownEnabled) } }
    /// The number the pointer countdown starts from.
    @Published var pointerCountdownSeconds: CountdownLength {
        didSet { set(pointerCountdownSeconds.rawValue, Keys.pointerCountdownSeconds) }
    }

    // MARK: General
    @Published var launchAtLogin: Bool { didSet { set(launchAtLogin, Keys.launchAtLogin) } }
    @Published var hasCompletedOnboarding: Bool { didSet { set(hasCompletedOnboarding, Keys.hasCompletedOnboarding) } }
    @Published var phonePickupsPerHour: Int { didSet { set(phonePickupsPerHour, Keys.phonePickupsPerHour) } }
    @Published var minutesPerPickup: Int { didSet { set(minutesPerPickup, Keys.minutesPerPickup) } }
    @Published var workHoursPerDay: Int { didSet { set(workHoursPerDay, Keys.workHoursPerDay) } }

    // MARK: Sync (#105)
    /// Shares the timer through the user's iCloud account; off until the user turns it on.
    @Published var syncEnabled: Bool { didSet { set(syncEnabled, Keys.syncEnabled) } }
    /// How often an iPhone or iPad reminds the user of a running phase.
    @Published var syncReminderFrequency: ReminderFrequency {
        didSet { set(syncReminderFrequency.rawValue, Keys.syncReminderFrequency) }
    }
    /// The devices this Mac's timer is sent to, by `SyncDevice.id`.
    @Published var syncEnabledDevices: Set<String> { didSet { setCodable(syncEnabledDevices, Keys.syncEnabledDevices) } }
    /// Whether a timer started on another Mac shows up here.
    @Published var syncFollowsOtherMacs: Bool { didSet { set(syncFollowsOtherMacs, Keys.syncFollowsOtherMacs) } }

    // MARK: Settings window
    @Published var lastSettingsTab: SettingsTab { didSet { set(lastSettingsTab.rawValue, Keys.lastSettingsTab) } }

    // MARK: - Init

    /// Registers defaults on `userDefaults` and loads every property from it.
    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        Self.registerDefaults(in: userDefaults)

        focusMinutes = userDefaults.integer(forKey: Keys.focusMinutes)
        shortBreakMinutes = userDefaults.integer(forKey: Keys.shortBreakMinutes)
        longBreakMinutes = userDefaults.integer(forKey: Keys.longBreakMinutes)
        roundsPerSet = userDefaults.integer(forKey: Keys.roundsPerSet)
        autoStartNextPhase = userDefaults.bool(forKey: Keys.autoStartNextPhase)

        pinsVisible = userDefaults.bool(forKey: Keys.pinsVisible)
        showOnAllDisplays = userDefaults.bool(forKey: Keys.showOnAllDisplays)
        pinSize = Self.enumValue(PinSize.self, userDefaults, Keys.pinSize, default: .regular)
        pinOpacity = userDefaults.double(forKey: Keys.pinOpacity)
        pinPositions = Self.codableValue([DisplayID: CGPoint].self, userDefaults, Keys.pinPositions) ?? [:]
        enabledDisplays = Self.codableValue(Set<DisplayID>.self, userDefaults, Keys.enabledDisplays) ?? []
        singlePinDisplay = Self.codableValue(DisplayID.self, userDefaults, Keys.singlePinDisplay)

        menuBarOnly = userDefaults.bool(forKey: Keys.menuBarOnly)
        showDockIcon = userDefaults.bool(forKey: Keys.showDockIcon)
        accentColorMode = Self.enumValue(AccentColorMode.self, userDefaults, Keys.accentColorMode, default: .systemAccent)
        themeColor = userDefaults.string(forKey: Keys.themeColor) ?? "#007AFF"

        focusEndSound = Self.enumValue(SoundChoice.self, userDefaults, Keys.focusEndSound, default: .bell)
        breakEndSound = Self.enumValue(SoundChoice.self, userDefaults, Keys.breakEndSound, default: .chime)
        volume = userDefaults.double(forKey: Keys.volume)
        muted = userDefaults.bool(forKey: Keys.muted)
        tickEnabled = userDefaults.bool(forKey: Keys.tickEnabled)
        tickSeconds = CountdownLength(rawValue: userDefaults.integer(forKey: Keys.tickSeconds)) ?? .ten
        respectDoNotDisturb = userDefaults.bool(forKey: Keys.respectDoNotDisturb)
        pointerCountdownEnabled = userDefaults.bool(forKey: Keys.pointerCountdownEnabled)
        pointerCountdownSeconds = CountdownLength(rawValue: userDefaults.integer(forKey: Keys.pointerCountdownSeconds)) ?? .five

        launchAtLogin = userDefaults.bool(forKey: Keys.launchAtLogin)
        hasCompletedOnboarding = userDefaults.bool(forKey: Keys.hasCompletedOnboarding)
        phonePickupsPerHour = userDefaults.integer(forKey: Keys.phonePickupsPerHour)
        minutesPerPickup = userDefaults.integer(forKey: Keys.minutesPerPickup)
        workHoursPerDay = userDefaults.integer(forKey: Keys.workHoursPerDay)

        syncEnabled = userDefaults.bool(forKey: Keys.syncEnabled)
        syncReminderFrequency = Self.enumValue(ReminderFrequency.self, userDefaults, Keys.syncReminderFrequency, default: .once)
        syncEnabledDevices = Self.codableValue(Set<String>.self, userDefaults, Keys.syncEnabledDevices) ?? []
        syncFollowsOtherMacs = userDefaults.bool(forKey: Keys.syncFollowsOtherMacs)

        lastSettingsTab = Self.enumValue(SettingsTab.self, userDefaults, Keys.lastSettingsTab, default: .general)
    }

    /// Registers the default for every key so first reads return defaults. Safe to call repeatedly.
    static func registerDefaults(in userDefaults: UserDefaults = .standard) {
        userDefaults.register(defaults: defaults)
    }

    // MARK: - Actions

    /// 30 / 5 / 15 minutes, 4 rounds: the starting values, restored by Settings › Timer "Defaults".
    static let defaultTimerMinutes = (focus: 30, shortBreak: 5, longBreak: 15, rounds: 4)

    /// Settings › Timer "Defaults" › Restore: 30 / 5 / 15 minutes, 4 rounds. Auto-start is left alone.
    func restoreTimerDefaults() {
        focusMinutes = Self.defaultTimerMinutes.focus
        shortBreakMinutes = Self.defaultTimerMinutes.shortBreak
        longBreakMinutes = Self.defaultTimerMinutes.longBreak
        roundsPerSet = Self.defaultTimerMinutes.rounds
    }

    /// True while every timer value is at its default, so the Restore button can be disabled.
    var timerIsAtDefaults: Bool {
        focusMinutes == Self.defaultTimerMinutes.focus
            && shortBreakMinutes == Self.defaultTimerMinutes.shortBreak
            && longBreakMinutes == Self.defaultTimerMinutes.longBreak
            && roundsPerSet == Self.defaultTimerMinutes.rounds
    }

    // MARK: - Derived

    /// The ring and control colour (FR-17): the system accent, or the theme colour when chosen.
    /// `PinView` and `PopoverView` both read this, so they switch together.
    var accentColor: NSColor {
        Self.makeAccentColor(mode: accentColorMode, themeHex: themeColor)
    }

    /// Emits the current accent colour and every change to it.
    var accentColorPublisher: AnyPublisher<NSColor, Never> {
        $accentColorMode
            .combineLatest($themeColor)
            .map { mode, hex in Self.makeAccentColor(mode: mode, themeHex: hex) }
            .eraseToAnyPublisher()
    }

    static func makeAccentColor(mode: AccentColorMode, themeHex: String) -> NSColor {
        switch mode {
        case .systemAccent: .controlAccentColor
        case .theme: NSColor(hex: themeHex) ?? .controlAccentColor
        }
    }

    /// The engine configuration implied by the current timer settings.
    var timerConfiguration: TimerConfiguration {
        Self.makeTimerConfiguration(
            focusMinutes: focusMinutes,
            shortBreakMinutes: shortBreakMinutes,
            longBreakMinutes: longBreakMinutes,
            roundsPerSet: roundsPerSet,
            autoStartNextPhase: autoStartNextPhase
        )
    }

    /// Emits whenever any timer-related setting changes.
    var timerConfigurationPublisher: AnyPublisher<TimerConfiguration, Never> {
        let durations: AnyPublisher<Minutes, Never> = Publishers
            .CombineLatest3($focusMinutes, $shortBreakMinutes, $longBreakMinutes)
            .map { focus, short, long in Minutes(focus: focus, shortBreak: short, longBreak: long) }
            .eraseToAnyPublisher()
        let rounds: AnyPublisher<(Int, Bool), Never> = Publishers
            .CombineLatest($roundsPerSet, $autoStartNextPhase)
            .eraseToAnyPublisher()
        return Publishers.CombineLatest(durations, rounds)
            .map { (minutes: Minutes, rounds: (Int, Bool)) -> TimerConfiguration in
                Self.makeTimerConfiguration(
                    focusMinutes: minutes.focus,
                    shortBreakMinutes: minutes.shortBreak,
                    longBreakMinutes: minutes.longBreak,
                    roundsPerSet: rounds.0,
                    autoStartNextPhase: rounds.1
                )
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    private struct Minutes: Equatable {
        var focus: Int
        var shortBreak: Int
        var longBreak: Int
    }

    private static func makeTimerConfiguration(
        focusMinutes: Int,
        shortBreakMinutes: Int,
        longBreakMinutes: Int,
        roundsPerSet: Int,
        autoStartNextPhase: Bool
    ) -> TimerConfiguration {
        TimerConfiguration(
            focusDuration: TimeInterval(focusMinutes * 60),
            shortBreakDuration: TimeInterval(shortBreakMinutes * 60),
            longBreakDuration: TimeInterval(longBreakMinutes * 60),
            roundsPerSet: roundsPerSet,
            autoStartNextPhase: autoStartNextPhase
        )
    }

    // MARK: - Helpers

    private func set(_ value: Any, _ key: String) {
        userDefaults.set(value, forKey: key)
    }

    private func setCodable<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            userDefaults.set(data, forKey: key)
        }
    }

    private static func enumValue<T: RawRepresentable>(
        _ type: T.Type, _ userDefaults: UserDefaults, _ key: String, default fallback: T
    ) -> T where T.RawValue == String {
        guard let raw = userDefaults.string(forKey: key) else { return fallback }
        return T(rawValue: raw) ?? fallback
    }

    private static func codableValue<T: Decodable>(_ type: T.Type, _ userDefaults: UserDefaults, _ key: String) -> T? {
        guard let data = userDefaults.data(forKey: key), !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
