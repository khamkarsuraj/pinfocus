import CoreGraphics
import Foundation

/// Pure geometry for where a pin sits on a display (FR-8).
///
/// A saved position is a *fraction* of the display's `visibleFrame`, not a point: `(0, 0)` is the
/// bottom-left corner, `(1, 1)` the top-right. A resolution change therefore keeps the pin in the same
/// corner, and a fraction always resolves to a point fully inside the display.
enum PinPlacement {
    /// Fraction of the visible frame that `origin` sits at, clamped to `0...1` on each axis.
    static func fraction(of origin: CGPoint, size: CGSize, in visibleFrame: CGRect) -> CGPoint {
        let room = freeRoom(for: size, in: visibleFrame)
        return CGPoint(
            x: clampUnit((origin.x - visibleFrame.minX) / room.width),
            y: clampUnit((origin.y - visibleFrame.minY) / room.height)
        )
    }

    /// The origin for a saved fraction. Out-of-range fractions are clamped, so the pin stays on screen.
    static func origin(fraction: CGPoint, size: CGSize, in visibleFrame: CGRect) -> CGPoint {
        let room = freeRoom(for: size, in: visibleFrame)
        return CGPoint(
            x: visibleFrame.minX + clampUnit(fraction.x) * room.width,
            y: visibleFrame.minY + clampUnit(fraction.y) * room.height
        )
    }

    /// The nearest origin at which the whole pin stays inside `visibleFrame`.
    static func clamped(_ origin: CGPoint, size: CGSize, in visibleFrame: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(origin.x, visibleFrame.minX), max(visibleFrame.minX, visibleFrame.maxX - size.width)),
            y: min(max(origin.y, visibleFrame.minY), max(visibleFrame.minY, visibleFrame.maxY - size.height))
        )
    }

    /// Which of `frames` a dropped pin landed on: the one under its centre, else the one it overlaps most.
    /// Nil when it overlaps none of them.
    static func landingIndex(of pin: CGRect, in frames: [CGRect]) -> Int? {
        let centre = CGPoint(x: pin.midX, y: pin.midY)
        if let index = frames.firstIndex(where: { $0.contains(centre) }) {
            return index
        }
        let overlaps = frames.map { frame -> CGFloat in
            let shared = frame.intersection(pin)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        guard let best = overlaps.indices.max(by: { overlaps[$0] < overlaps[$1] }), overlaps[best] > 0 else {
            return nil
        }
        return best
    }

    /// How far the origin can travel on each axis while the pin stays inside the frame. Never zero, so
    /// a pin larger than the display resolves to the frame's origin instead of dividing by zero.
    private static func freeRoom(for size: CGSize, in visibleFrame: CGRect) -> CGSize {
        CGSize(
            width: max(1, visibleFrame.width - size.width),
            height: max(1, visibleFrame.height - size.height)
        )
    }

    private static func clampUnit(_ value: CGFloat) -> CGFloat {
        value.isFinite ? min(max(value, 0), 1) : 0
    }
}
