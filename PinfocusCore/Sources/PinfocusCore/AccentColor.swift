import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(UIKit)
import UIKit
#endif

/// The timer's colour on a synced device: the Mac's ring and control colour, carried as `#RRGGBB`.
public enum AccentColor {
    /// The system blue, used when a snapshot carries no colour.
    public static let defaultHex = "#007AFF"

    /// sRGB components, 0 to 1.
    public struct RGB: Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double
    }

    /// The components of `#RRGGBB` (case-insensitive, `#` optional); nil for anything else.
    public static func components(_ hex: String) -> RGB? {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return RGB(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    #if canImport(SwiftUI)
    /// The colour for `hex`, or the default blue. Breaks use it at 45 % like the Mac's ring; paused and idle
    /// are grey.
    public static func color(_ hex: String?) -> Color {
        let rgb = components(hex ?? defaultHex) ?? components(defaultHex)!
        return Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: 1)
    }

    public static func ringColor(_ hex: String?, phase: TimerPhase, state: TimerState) -> Color {
        switch state {
        case .paused, .idle:
            return Color.secondary
        case .running:
            if phase.isBreak {
                return color(hex).opacity(0.45)
            }
            return color(hex)
        }
    }
    #endif

    #if canImport(UIKit)
    /// The same colour for UIKit, which the shield panel is built from.
    public static func uiColor(_ hex: String?) -> UIColor {
        let rgb = components(hex ?? defaultHex) ?? components(defaultHex)!
        return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
    #endif
}
