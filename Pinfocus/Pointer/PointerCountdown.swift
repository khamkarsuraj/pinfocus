import CoreGraphics
import Foundation
import PinfocusCore

/// What the bubble beside the pointer says through the last seconds of a phase (#75): "Break in 3" as
/// focus runs out, "Long break in 3" before the set's last break, "Break ends in 3" as a break runs out.
struct PointerCountdown: Equatable, Sendable {
    /// Whole seconds left, rounded up as the pin shows them: from `length` down to 1.
    let seconds: Int
    /// The phase that starts when this one runs out.
    let upcoming: TimerPhase
    /// The phase's last this-many seconds are counted (Settings › Sounds, 5 or 10).
    let length: CountdownLength

    /// The countdown with `remaining` seconds left before `upcoming` starts, or nil outside the last
    /// `length` seconds.
    init?(remaining: TimeInterval, upcoming: TimerPhase, length: CountdownLength = .five) {
        let seconds = PinTimeFormatter.wholeSeconds(remaining)
        guard (1...length.seconds).contains(seconds) else { return nil }
        self.seconds = seconds
        self.upcoming = upcoming
        self.length = length
    }

    /// The words before the number.
    var lead: String {
        switch upcoming {
        case .shortBreak: "Break in"
        case .longBreak: "Long break in"
        case .focus: "Break ends in"
        }
    }

    /// "Break in 3"
    var text: String { "\(lead) \(seconds)" }

    /// "Break in 3 seconds", for VoiceOver.
    var spoken: String { "\(lead) \(seconds) second\(seconds == 1 ? "" : "s")" }

    /// How much of the countdown is left, 1 at its first number down to 1/`length` at its last.
    var fraction: Double { Double(seconds) / Double(length.seconds) }
}

/// Where the bubble sits: beside the arrow like a help tag, flipped to the other side near a screen edge so
/// it stays whole on the pointer's own screen.
enum PointerCountdownPlacement {
    /// Gap from the pointer's hot spot (the arrow's tip) to the bubble's left edge, clear of the arrow.
    static let gapRight: CGFloat = 16
    /// Gap from the hot spot to the bubble's right edge when it flips left. The arrow points that way, so
    /// less room is needed.
    static let gapLeft: CGFloat = 8
    /// How far below the tip the bubble's top edge sits, or above it when it flips up.
    static let gapVertical: CGFloat = 8

    /// Bottom-left origin, in screen coordinates, of a bubble of `size` beside `pointer` on `screen`.
    /// `screen` is nil when no display reports a frame; the bubble then just sits beside the pointer.
    static func origin(pointer: CGPoint, size: CGSize, screen: CGRect?) -> CGPoint {
        var x = pointer.x + gapRight
        var y = pointer.y - gapVertical - size.height
        guard let screen else { return CGPoint(x: x, y: y) }
        if x + size.width > screen.maxX {
            x = pointer.x - gapLeft - size.width
        }
        if y < screen.minY {
            y = pointer.y + gapVertical
        }
        x = min(max(x, screen.minX), screen.maxX - size.width)
        y = min(max(y, screen.minY), screen.maxY - size.height)
        return CGPoint(x: x, y: y)
    }

    /// The frame of the screen the pointer is on: the one that contains it, edges included (the pointer
    /// can rest on a screen's top or right edge), else the nearest, else nil when there are none.
    static func screen(containing pointer: CGPoint, in frames: [CGRect]) -> CGRect? {
        if let frame = frames.first(where: { $0.minX...$0.maxX ~= pointer.x && $0.minY...$0.maxY ~= pointer.y }) {
            return frame
        }
        return frames.min { distance(from: pointer, to: $0) < distance(from: pointer, to: $1) }
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}
