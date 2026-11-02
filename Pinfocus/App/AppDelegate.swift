import AppKit
import Combine

/// Owns the long-lived controllers. Created once by `PinfocusApp` via `NSApplicationDelegateAdaptor`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let settings: SettingsStore
    let engine: TimerEngine

    private(set) var pinWindowController: PinWindowController?
    private(set) var menuBarController: MenuBarController?
    private(set) var soundPlayer: SoundPlayer?
    private var cancellables = Set<AnyCancellable>()

    override init() {
        SettingsStore.registerDefaults()
        settings = SettingsStore()
        engine = TimerEngine(configuration: settings.timerConfiguration)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Settings feed the engine; changes apply to the next phase (see TimerEngine).
        settings.timerConfigurationPublisher
            .sink { [engine] configuration in engine.configuration = configuration }
            .store(in: &cancellables)

        let pins = PinWindowController(engine: engine, settings: settings)
        pinWindowController = pins
        // Future owners (M3–M4). Stubs today so the ownership graph is in place.
        menuBarController = MenuBarController(engine: engine, settings: settings)
        soundPlayer = SoundPlayer(engine: engine, settings: settings)

        pins.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
