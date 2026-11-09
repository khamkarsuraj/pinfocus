import AppKit

/// Activates the app for the popover and the Settings window, then hands activation back to the app the
/// user was in, so neither surface leaves the user with no frontmost app (design principle 1: never steals
/// focus for longer than the user asked).
@MainActor
final class ActivationHelper {
    static let shared = ActivationHelper()

    /// The app that was frontmost before `activate()`, while we hold activation on its behalf.
    private(set) var previousApp: NSRunningApplication?

    /// Until when a window of ours is on its way, so `yieldIfIdle` waits for it instead of handing
    /// activation back first (the Settings scene can take a run loop turn or two to put its window up).
    private(set) var windowExpectedUntil: Date = .distantPast

    /// A window the user is working in: Settings or onboarding, which are the titled ones. The pins,
    /// the chip highlight and the popover are not.
    static func frontWindow() -> NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.canBecomeKey && $0.styleMask.contains(.titled) }
    }

    /// Puts `window` in front of every app's windows and makes it key.
    ///
    /// macOS can turn the activation down. On macOS 26 WindowServer rejects it as an "expired request"
    /// once the app has been activated some other way since launch (a Dock click, or the Dock icon
    /// setting changing), because AppKit keeps sending its launch-time timestamp. A plain
    /// `makeKeyAndOrderFront` from an inactive app puts the window behind the active app's windows, so the
    /// window is also ordered front regardless; the first click in it then activates the app.
    static func bringForward(_ window: NSWindow) {
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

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

    /// Call before asking for a window that may arrive a turn or two later (Settings…), so a popover
    /// closing in between does not hand activation away while the window is still on its way.
    func expectWindow(within seconds: TimeInterval = 1) {
        windowExpectedUntil = max(windowExpectedUntil, Date().addingTimeInterval(seconds))
    }

    /// Returns activation to the previous app when nothing of ours is left in front: no Settings or
    /// onboarding window (the pins never take key). The check runs on the next run loop turn, or once
    /// an expected window has had its chance to appear.
    func yieldIfIdle() {
        let delay = max(0, windowExpectedUntil.timeIntervalSinceNow)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.yieldNowIfIdle() }
    }

    private func yieldNowIfIdle() {
        guard NSApp.isActive, let previousApp, !previousApp.isTerminated else { return }
        guard Self.frontWindow() == nil else { return }
        self.previousApp = nil
        if #available(macOS 14, *) {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate()
        } else {
            previousApp.activate(options: [])
        }
    }
}
