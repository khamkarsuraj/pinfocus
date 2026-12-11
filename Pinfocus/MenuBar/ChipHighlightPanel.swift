import AppKit
import SwiftUI

/// A transparent, click-through panel that draws a 2 pt rounded ring just outside the chip, above the
/// menu bar.
final class ChipHighlightPanel: NSPanel {
    static let inset: CGFloat = -4
    static let lineWidth: CGFloat = 2

    init(around chipFrame: NSRect, accent: NSColor) {
        let frame = chipFrame.insetBy(dx: Self.inset, dy: Self.inset)
        super.init(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        contentView = RingView(accent: accent)
        setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Fades the ring to a quarter and back `times` times across `seconds`. The steps are scheduled up
    /// front rather than chained on animation completions, which only arrive while the run loop spins.
    func pulse(times: Int, over seconds: TimeInterval) {
        guard times > 0 else { return }
        let half = seconds / Double(times) / 2
        for step in 0..<(times * 2) {
            let target: CGFloat = step.isMultiple(of: 2) ? 0.25 : 1
            DispatchQueue.main.asyncAfter(deadline: .now() + half * Double(step)) { [weak self] in
                guard let self, isVisible else { return }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = half
                    self.animator().alphaValue = target
                }
            }
        }
    }

    func fadeOut(then completion: @escaping @MainActor () -> Void) {
        let duration = 0.3
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            animator().alphaValue = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: completion)
    }

    private final class RingView: NSView {
        let accent: NSColor

        init(accent: NSColor) {
            self.accent = accent
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func draw(_ dirtyRect: NSRect) {
            let width = ChipHighlightPanel.lineWidth
            let radius = ChipImage.cornerRadius - ChipHighlightPanel.inset
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2), xRadius: radius, yRadius: radius)
            path.lineWidth = width
            accent.setStroke()
            path.stroke()
        }
    }
}
