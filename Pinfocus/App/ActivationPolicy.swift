import AppKit
import Combine

/// Shows or hides the Dock icon from the two General settings (FR-20).
///
/// The app ships as `LSUIElement` so no Dock icon flashes at launch; `apply()` runs before the first
/// window is shown and switches to `.regular` when the Dock icon is wanted. Menu-bar-only mode also hides
/// the pins: `PinWindowController` treats it like "Hide pins" without touching `pinsVisible`, so turning
/// it off brings back whatever the user had before.
@MainActor
final class ActivationPolicyController {
    private let settings: SettingsStore
    private var cancellables = Set<AnyCancellable>()

    init(settings: SettingsStore) {
        self.settings = settings
    }

    /// `.accessory` (no Dock icon) in menu-bar-only mode or when the Dock icon is switched off.
    static func policy(menuBarOnly: Bool, showDockIcon: Bool) -> NSApplication.ActivationPolicy {
        menuBarOnly || !showDockIcon ? .accessory : .regular
    }

    /// Applies the current settings now and follows every later change.
    func start() {
        apply(menuBarOnly: settings.menuBarOnly, showDockIcon: settings.showDockIcon)
        settings.$menuBarOnly
            .combineLatest(settings.$showDockIcon)
            .dropFirst()
            .removeDuplicates { $0 == $1 }
            .sink { [weak self] menuBarOnly, showDockIcon in
                self?.apply(menuBarOnly: menuBarOnly, showDockIcon: showDockIcon)
            }
            .store(in: &cancellables)
    }

    private func apply(menuBarOnly: Bool, showDockIcon: Bool) {
        let policy = Self.policy(menuBarOnly: menuBarOnly, showDockIcon: showDockIcon)
        guard NSApp.activationPolicy() != policy else { return }
        let wasActive = NSApp.isActive
        NSApp.setActivationPolicy(policy)
        // Changing the policy deactivates the app a moment later (macOS picks another app to be in front),
        // and AppKit only rebuilds the main menu on the next activation. The Settings window is in front
        // when this changes, so bring it back once that deactivation has gone through. macOS may refuse
        // the activation; the window still goes back above the other apps (`ActivationHelper.bringForward`).
        guard wasActive else { return }
        // The deactivation lands a little after the call; the first retry usually comes too early.
        for delay in [0.1, 0.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard !NSApp.isActive else { return }
                NSApp.activate(ignoringOtherApps: true)
                ActivationHelper.frontWindow().map(ActivationHelper.bringForward)
            }
        }
    }
}
