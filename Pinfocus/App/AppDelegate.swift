import AppKit
import Combine

/// Owns the long-lived controllers. Created once by `PinfocusApp` via `NSApplicationDelegateAdaptor`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let settings: SettingsStore
    let engine: TimerEngine

    private(set) var shortcuts: ShortcutController?
    private(set) var pinWindowController: PinWindowController?
    private(set) var menuBarController: MenuBarController?
    private(set) var soundPlayer: SoundPlayer?
    private var pinSpike: PinSpikeController?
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

        let shortcuts = ShortcutController(engine: engine, settings: settings)
        shortcuts.register()
        self.shortcuts = shortcuts

        // Future owners (M2–M4). Stubs today so the ownership graph is in place.
        pinWindowController = PinWindowController(engine: engine, settings: settings)
        menuBarController = MenuBarController(engine: engine, settings: settings)
        soundPlayer = SoundPlayer(engine: engine, settings: settings)

        if CommandLine.arguments.contains("--pin-spike") {
            let spike = PinSpikeController(engine: engine)
            spike.show()
            pinSpike = spike
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
