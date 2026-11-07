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
    let soundPlayer: SoundPlayer
    let launchAtLogin: LaunchAtLoginController
    private var cancellables = Set<AnyCancellable>()

    override init() {
        SettingsStore.registerDefaults()
        settings = SettingsStore()
        engine = TimerEngine(configuration: settings.timerConfiguration)
        soundPlayer = SoundPlayer(engine: engine, settings: settings)
        launchAtLogin = LaunchAtLoginController(settings: settings)
        super.init()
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

        let pins = PinWindowController(engine: engine, settings: settings)
        pinWindowController = pins
        pins.start()

        // Sounds are preloaded here, after the chip and pins are up, so they never delay the first paint.
        soundPlayer.start()
        launchAtLogin.start()

        // Closing the last real window (Settings) hands activation back to the app the user came from.
        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)
            .receive(on: DispatchQueue.main)
            .sink { _ in ActivationHelper.shared.yieldIfIdle() }
            .store(in: &cancellables)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
