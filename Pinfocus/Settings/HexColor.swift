import AppKit

extension NSColor {
    /// Parses `#RRGGBB` (case-insensitive, `#` optional) as an sRGB colour. Anything else is `nil`.
    convenience init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    /// `#RRGGBB` in sRGB, upper case. Alpha is dropped.
    var hexString: String {
        let color = usingColorSpace(.sRGB) ?? self
        let channel = { (component: CGFloat) in Int((max(0, min(1, component)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(color.redComponent), channel(color.greenComponent), channel(color.blueComponent))
    }

    /// WCAG relative luminance, 0 (black) to 1 (white).
    var relativeLuminance: Double {
        let color = usingColorSpace(.sRGB) ?? self
        func linear(_ component: CGFloat) -> Double {
            let value = Double(component)
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }

    /// WCAG contrast ratio between two colours, 1 to 21.
    func contrastRatio(against other: NSColor) -> Double {
        let first = relativeLuminance
        let second = other.relativeLuminance
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }
}

/// The theme colour is used for the ring and controls on light and dark surfaces (Settings › Appearance).
enum ThemeColorContrast {
    /// Minimum ratio for graphical objects and UI components (WCAG 1.4.11).
    static let minimumRatio = 3.0

    /// `true` when the colour reaches 3:1 against both white and black, so it reads on either appearance.
    static func isLegible(_ hex: String) -> Bool {
        guard let color = NSColor(hex: hex) else { return false }
        return color.contrastRatio(against: .white) >= minimumRatio && color.contrastRatio(against: .black) >= minimumRatio
    }
}
