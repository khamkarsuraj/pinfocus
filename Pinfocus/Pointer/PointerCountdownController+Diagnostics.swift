import AppKit
import os

extension PointerCountdownController {
    private static let logger = Logger(subsystem: "app.pinfocus.mac", category: "PointerCountdown")

    /// What the bubble's panel reports shortly after it is ordered in, for full-screen reports (#133): read
    /// with `log show --predicate 'subsystem == "app.pinfocus.mac"' --info`.
    func logShown() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, let panel else { return }
            let pointer = NSEvent.mouseLocation
            let above = (CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow], CGWindowID(panel.windowNumber)) as? [[String: Any]] ?? [])
                .map { "\($0[kCGWindowOwnerName as String] ?? "?")/\($0[kCGWindowLayer as String] ?? "?")" }
            Self.logger.info(
                """
                Bubble "\(self.countdown?.text ?? "nil", privacy: .public)" visible=\(panel.isVisible) \
                alpha=\(panel.alphaValue) occlusionVisible=\(panel.occlusionState.contains(.visible)) \
                onActiveSpace=\(panel.isOnActiveSpace) level=\(panel.level.rawValue) \
                frame=\(NSStringFromRect(panel.frame), privacy: .public) \
                pointer=\(NSStringFromPoint(pointer), privacy: .public) \
                screen=\(panel.screen?.localizedName ?? "none", privacy: .public) \
                following=\(self.isFollowingPointer) \
                above=\(above.joined(separator: " "), privacy: .public)
                """
            )
        }
    }
}
