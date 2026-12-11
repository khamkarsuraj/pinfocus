import AppKit
import os

extension MenuBarController {
    /// Where the popover ended up against where the click was, for full-screen and multi-display reports
    /// (#113): read with `log show --predicate 'subsystem == "app.pinfocus.mac"' --info`.
    func logPopoverPlacement(_ popover: NSPopover, clickAt mouse: NSPoint) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self, weak popover] in
            guard let self, let popover else { return }
            let window = popover.contentViewController?.view.window
            let button = statusItem?.button?.window
            let screen = window?.screen?.localizedName ?? "none"
            let clickScreen = NSScreen.screens.first { $0.frame.contains(mouse) }?.localizedName ?? "none"
            let frame = window.map { NSStringFromRect($0.frame) } ?? "no window"
            let buttonFrame = button.map { NSStringFromRect($0.frame) } ?? "no window"
            let visible = window?.isVisible == true
            let occluded = window.map { !$0.occlusionState.contains(.visible) } ?? true
            let onSpace = window?.isOnActiveSpace == true
            let level = window?.level.rawValue ?? 0
            let behavior = window?.collectionBehavior.rawValue ?? 0
            let full = NSApp.presentationOptions.contains(.fullScreen)
            logger.info(
                """
                Popover shown=\(popover.isShown) frame=\(frame) on \(screen); click at \
                \(NSStringFromPoint(mouse)) on \(clickScreen); chip window \(buttonFrame); \
                visible=\(visible) occluded=\(occluded) onActiveSpace=\(onSpace) level=\(level) \
                behavior=\(behavior) key=\(window?.isKeyWindow == true) appFullScreen=\(full) \
                screens=\(NSScreen.screens.map { "\($0.localizedName) \(NSStringFromRect($0.frame))" })
                """
            )
        }
    }
}
