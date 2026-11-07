import AppKit

/// Activates the app for the popover and the Settings window, then hands activation back to the app the
/// user was in, so neither surface leaves the user with no frontmost app (design principle 1: never steals
/// focus for longer than the user asked).
@MainActor
final class ActivationHelper {
    static let shared = ActivationHelper()

    /// The app that was frontmost before `activate()`, while we hold activation on its behalf.
    private(set) var previousApp: NSRunningApplication?

    /// Brings the app forward, remembering who was in front.
    func activate() {
        if !NSApp.isActive, let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = frontmost
        }
        // On macOS 14+ the cooperative `activate()` is refused for a status item click, so the app would
        // never become active and the popover would get no key events; the older call still honours it.
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Returns activation to the previous app when nothing of ours is left in front: no visible window
    /// other than the pins (which never take key) and no open popover. The check runs on the next run
    /// loop turn, so a window being opened as the popover closes (Settings…) still counts.
    func yieldIfIdle() {
        DispatchQueue.main.async { self.yieldNowIfIdle() }
    }

    private func yieldNowIfIdle() {
        guard NSApp.isActive, let previousApp, !previousApp.isTerminated else { return }
        let hasVisibleWindow = NSApp.windows.contains { $0.isVisible && !($0 is PinPanel) && $0.canBecomeKey }
        guard !hasVisibleWindow else { return }
        self.previousApp = nil
        if #available(macOS 14, *) {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate()
        } else {
            previousApp.activate(options: [])
        }
    }
}
