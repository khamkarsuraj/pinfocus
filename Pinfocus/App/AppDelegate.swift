import AppKit
import Combine

/// Owns the long-lived controllers. Created once by `PinfocusApp` via `NSApplicationDelegateAdaptor`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let settings: SettingsStore
    let engine: TimerEngine

    private(set) var activationPolicy: ActivationPolicyController?
    private(set) var pinWindowController: PinWindowController?
    private(set) var menuBarController: MenuBarController?
    private(set) var onboarding: OnboardingController!
    let soundPlayer: SoundPlayer
    let launchAtLogin: LaunchAtLoginController
    private var cancellables = Set<AnyCancellable>()
    private var pinsStarted = false

    override init() {
        SettingsStore.registerDefaults()
        settings = SettingsStore()
        engine = TimerEngine(configuration: settings.timerConfiguration)
        soundPlayer = SoundPlayer(engine: engine, settings: settings)
        launchAtLogin = LaunchAtLoginController(settings: settings)
        super.init()
        onboarding = OnboardingController(settings: settings, actions: OnboardingFlow.Actions(
            placeFirstPin: { [weak self] in self?.startPins() },
            highlightChip: { [weak self] in self?.menuBarController?.highlightChip() },
            startFocus: { [engine] in engine.start() }
        ))
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Dock icon on or off before any window exists (FR-20).
        let policy = ActivationPolicyController(settings: settings)
        activationPolicy = policy
        policy.start()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MenuShortcuts.keepMainMenuBare()

        // The chip first: it is the always-available surface (NFR Startup).
        let menuBar = MenuBarController(engine: engine, settings: settings)
        menuBarController = menuBar
        menuBar.start()

        // Settings feed the engine; changes apply to the next phase (see TimerEngine).
        settings.timerConfigurationPublisher
            .sink { [engine] configuration in engine.configuration = configuration }
            .store(in: &cancellables)

        pinWindowController = PinWindowController(engine: engine, settings: settings)
        // First launch: the pins wait for onboarding's last step (or Skip), so "Your first pin is on
        // screen" is true the moment it is read (FR-29). Every later launch shows them straight away.
        if !onboarding.presentIfNeeded() {
            startPins()
        }

        // Sounds are preloaded here, after the chip and pins are up, so they never delay the first paint.
        soundPlayer.start()
        launchAtLogin.start()

        // A new system accent (System Settings › Appearance) re-tints the pins and the popover live.
        NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [settings] _ in settings.objectWillChange.send() }
            .store(in: &cancellables)

        // Closing the last real window (Settings) hands activation back to the app the user came from.
        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)
            .receive(on: DispatchQueue.main)
            .sink { _ in ActivationHelper.shared.yieldIfIdle() }
            .store(in: &cancellables)
    }

    /// Shows the pins. Safe to call more than once: onboarding asks on step 5 and again on Skip.
    func startPins() {
        guard !pinsStarted else { return }
        pinsStarted = true
        pinWindowController?.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
