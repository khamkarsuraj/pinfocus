import AppKit
import SwiftUI

/// The Cobalt look (the "Cobalt — all screens" design page): one deep blue with a dotted texture
/// behind dark glass, heavy headlines, wide see-through rows, white check toggles and pill
/// buttons. Settings, onboarding and the popover are always Cobalt; pins follow light and dark.
enum Cobalt {
    static let cobalt = Color(cobaltHex: 0x1F33E0)
    static let deepCobalt = Color(cobaltHex: 0x1726B4)
    static let night = Color(cobaltHex: 0x0A0F45)
    /// The tint of dark glass: used at 50–70 % over a blur.
    static let glass = Color(cobaltHex: 0x080C30)
    /// The pale cyan of the active tab and the primary buttons.
    static let accent = Color(cobaltHex: 0x8FE3FF)
    static let text = Color.white
    static let secondaryText = Color(cobaltHex: 0xD3D9FF)

    /// The theme swatches offered in Settings › Appearance: mid-tones, so each reads on a light and a dark pin.
    static let themeSwatches = ["#0A9BD6", "#DB7A00", "#1FA85C", "#EE4B93", "#8F73FF", "#007AFF"]

    /// Night on a light accent, white on a dark one, so a label on the accent always reads.
    static func onAccent(_ accent: NSColor) -> Color {
        accent.relativeLuminance > 0.3 ? night : .white
    }

    static func headline(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy)
    }
}

extension Color {
    /// An opaque sRGB colour from `0xRRGGBB`.
    init(cobaltHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// The surface of a pin and the pointer countdown where Liquid Glass is not drawn (before macOS 26, and
/// with Reduce Transparency): night in the dark appearance, white in the light one.
struct CobaltSurfacePalette {
    let scheme: ColorScheme

    private var isDark: Bool { scheme == .dark }

    var tint: Color { isDark ? Cobalt.glass.opacity(0.6) : .white.opacity(0.72) }
    /// The surface with Reduce Transparency on.
    var solid: Color { isDark ? Cobalt.night : Color(cobaltHex: 0xEEF1FA) }
}
