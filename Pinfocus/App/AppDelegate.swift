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
    let pointerCountdown: PointerCountdownController
    let launchAtLogin: LaunchAtLoginController
    /// Sync with iPhone, iPad and other Macs (#102). Idle until Settings › Sync turns it on.
    let syncController: SyncController
    #if DIRECT_DISTRIBUTION
    /// Direct-download build only: Sparkle's daily update check.
    let updates = UpdateController()
    #endif
    /// Settings › General "Software updates": Sparkle in the direct build, the App Store otherwise.
    let softwareUpdates: SoftwareUpdates
    /// What a click on the Dock icon brings forward, or opens when nothing is up. Replaced in tests, which
    /// share the host app's windows with every other suite.
    var frontWindow: @MainActor () -> NSWindow? = ActivationHelper.frontWindow
    var openSettings: @MainActor () -> Void = PinMenu.showSettingsWindow
    private var cancellables = Set<AnyCancellable>()
    private var pinsStarted = false

    override init() {
        SettingsStore.registerDefaults()
        settings = SettingsStore()
        engine = TimerEngine(configuration: settings.timerConfiguration)
        soundPlayer = SoundPlayer(engine: engine, settings: settings)
        pointerCountdown = PointerCountdownController(engine: engine, settings: settings)
        launchAtLogin = LaunchAtLoginController(settings: settings)
        syncController = SyncController(engine: engine, settings: settings)
        #if DIRECT_DISTRIBUTION
        softwareUpdates = updates.makeSoftwareUpdates()
        #else
        softwareUpdates = .appStore()
        #endif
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
        #if DIRECT_DISTRIBUTION
        let menuBar = MenuBarController(engine: engine, settings: settings, checkForUpdates: { [softwareUpdates] in
            softwareUpdates.check()
        })
        #else
        let menuBar = MenuBarController(engine: engine, settings: settings)
        #endif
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
        pointerCountdown.start()
        launchAtLogin.start()
        softwareUpdates.start()
        syncController.start()
        // iCloud's silent push on a change in the store (#103). No permission prompt: nothing is shown.
        NSApp.registerForRemoteNotifications()
        #if DIRECT_DISTRIBUTION
        // Last, so the network request never competes with the first paint.
        updates.start()
        #endif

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

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        syncController.didReceiveRemoteNotification()
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        syncController.didRegisterForRemoteNotifications()
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        syncController.didFailToRegisterForRemoteNotifications(error)
    }

    /// A click on the Dock icon (shown when "Show Dock icon" is on, FR-20) brings forward the window that
    /// is up, Settings or onboarding, and otherwise opens Settings, the app's only full window. The pins
    /// count as visible windows to AppKit, so `flag` says nothing useful and is ignored.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = frontWindow() {
            ActivationHelper.bringForward(window)
        } else {
            openSettings()
        }
        return false
    }
}
