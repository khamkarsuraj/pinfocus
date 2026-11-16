import AppKit
import PinfocusCore

/// How the chip looks (FR-18): filled during focus, outlined during a break, dimmed with a pause glyph when
/// paused, and an icon only when idle.
enum ChipStyle: Equatable, Sendable {
    case focus
    case breakOutlined
    case paused
    case idle
}

/// What the chip shows: a style and, unless idle, the `mm:ss` digits.
struct ChipContent: Equatable, Sendable {
    let style: ChipStyle
    let time: String?

    static let idle = ChipContent(style: .idle, time: nil)

    /// Derives the content from the engine's phase, state and remaining seconds.
    static func make(phase: TimerPhase, state: TimerState, remaining: TimeInterval) -> ChipContent {
        let time = PinTimeFormatter.clock(remaining)
        switch state {
        case .idle: return .idle
        case .paused: return ChipContent(style: .paused, time: time)
        case .running: return ChipContent(style: phase.isBreak ? .breakOutlined : .focus, time: time)
        }
    }

    /// "24 minutes 13 seconds remaining, Focus" for VoiceOver; "Idle" when nothing is running.
    static func accessibilityValue(phase: TimerPhase, state: TimerState, remaining: TimeInterval) -> String {
        switch state {
        case .idle: "Idle"
        case .paused: "\(PinTimeFormatter.spoken(remaining)) remaining, paused"
        case .running: "\(PinTimeFormatter.spoken(remaining)) remaining, \(phase.displayName)"
        }
    }
}

/// Draws the chip as a template image, so it takes the menu bar's label colour on every macOS version and
/// flips with the wallpaper on the transparent macOS 26 menu bar (Screens › Menu bar chip states).
///
/// 20 pt tall with a 6 pt radius; SF Mono 12 pt semibold digits, tabular, so the width only changes when
/// the digit count does. Focus is a filled chip with the digits knocked out; break is a 1 pt outline;
/// paused is the outline at secondary-label opacity with a pause glyph; idle is the ring-and-dot mark, no digits.
enum ChipImage {
    static let height: CGFloat = 20
    static let cornerRadius: CGFloat = 6
    static let horizontalPadding: CGFloat = 6
    static let borderWidth: CGFloat = 1
    static let pausedOpacity: CGFloat = 0.5
    /// The idle mark: the app icon's ring and dot, 18 pt, drawn by `Tools/generate_app_icon.swift` (#29).
    static let idleImageName = "MenuBarIdle"
    /// Fallback when the asset is missing (unit tests without the bundle).
    static let idleSymbolName = "pin.circle"
    static let idlePointSize: CGFloat = 18

    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)

    static func make(_ content: ChipContent) -> NSImage {
        let image: NSImage
        switch content.style {
        case .idle:
            image = idleImage()
        case .focus, .breakOutlined, .paused:
            image = chipImage(style: content.style, time: content.time ?? "")
        }
        image.isTemplate = true
        return image
    }

    /// Width of the chip for a given time string, before any scaling.
    static func size(for time: String) -> NSSize {
        let textWidth = (time as NSString).size(withAttributes: [.font: font]).width
        return NSSize(width: (textWidth + horizontalPadding * 2).rounded(.up), height: height)
    }

    private static func idleImage() -> NSImage {
        if let asset = NSImage(named: idleImageName) {
            return asset
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: idlePointSize, weight: .regular)
        let symbol = NSImage(systemSymbolName: idleSymbolName, accessibilityDescription: nil)
        return symbol?.withSymbolConfiguration(configuration) ?? NSImage(size: NSSize(width: idlePointSize, height: height))
    }

    private static func chipImage(style: ChipStyle, time: String) -> NSImage {
        let size = size(for: time)
        return NSImage(size: size, flipped: false) { rect in
            draw(style: style, time: time, in: rect)
            return true
        }
    }

    private static func draw(style: ChipStyle, time: String, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let alpha = style == .paused ? pausedOpacity : 1
        let ink = NSColor.black.withAlphaComponent(alpha)
        let shape = NSBezierPath(
            roundedRect: rect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2),
            xRadius: cornerRadius,
            yRadius: cornerRadius
        )

        if style == .focus {
            ink.setFill()
            shape.fill()
        } else {
            shape.lineWidth = borderWidth
            ink.setStroke()
            shape.stroke()
        }

        let text = NSAttributedString(string: time, attributes: [.font: font, .foregroundColor: ink])
        let textSize = text.size()
        let textOrigin = NSPoint(x: (rect.width - textSize.width) / 2, y: ((rect.height - textSize.height) / 2).rounded())
        context.saveGState()
        if style == .focus {
            // Knock the digits out of the fill so they take the menu bar's background colour.
            context.setBlendMode(.destinationOut)
        }
        text.draw(at: textOrigin)
        context.restoreGState()

        if style == .paused {
            drawPauseGlyph(in: rect, color: ink)
        }
    }

    /// Two 1.5 pt bars inside the left padding.
    private static func drawPauseGlyph(in rect: NSRect, color: NSColor) {
        color.setFill()
        let barHeight: CGFloat = 6
        let barWidth: CGFloat = 1.5
        let y = ((rect.height - barHeight) / 2).rounded()
        for x in [2.5, 5] as [CGFloat] {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: barWidth, height: barHeight), xRadius: 0.75, yRadius: 0.75).fill()
        }
    }
}
