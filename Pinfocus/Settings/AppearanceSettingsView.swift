import SwiftUI

/// Settings › Appearance (FR-17): the ring and control colour of the pins and the popover, either the
/// system accent or a theme colour picked from the Cobalt swatches or the colour panel.
struct AppearanceSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    private var usesTheme: Bool { settings.accentColorMode == .theme }

    var body: some View {
        CobaltPane(
            title: "Pick your colour.",
            subtitle: "Pins and the popover only. The menu bar chip stays monochrome."
        ) {
            SettingsPinHero()
        } rows: {
            CobaltRow(symbol: "paintpalette", title: "Ring and control colour") {
                CobaltSegmented(
                    title: "Ring and control colour",
                    selection: $settings.accentColorMode,
                    options: [
                        .init(value: .systemAccent, title: "System accent"),
                        .init(value: .theme, title: "Pinfocus theme"),
                    ]
                )
            }
            CobaltRow(symbol: "eyedropper", title: "Theme colour") {
                HStack(spacing: 10) {
                    ForEach(Cobalt.themeSwatches, id: \.self) { hex in
                        swatch(hex)
                    }
                    ColorPicker("Custom theme colour", selection: themeColor, supportsOpacity: false)
                        .labelsHidden()
                }
                .padding(.trailing, 6)
            }
            .disabled(!usesTheme)
            if usesTheme, !ThemeColorContrast.isLegible(settings.themeColor) {
                Label(
                    "This colour is hard to see on a light or dark pin. Try a darker or more saturated one.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.system(size: 12))
                .foregroundStyle(Cobalt.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }
            CobaltRow(symbol: "sun.max", title: "Light / dark") {
                Text("Follows the system")
                    .font(.system(size: 13))
                    .foregroundStyle(Cobalt.secondaryText)
                    .padding(.trailing, 6)
            }
        }
    }

    /// What VoiceOver calls each of `Cobalt.themeSwatches`, in place of its hex code.
    private static let swatchNames = [
        "#0A9BD6": "Cyan", "#DB7A00": "Amber", "#1FA85C": "Green",
        "#EE4B93": "Pink", "#8F73FF": "Violet", "#007AFF": "Blue",
    ]

    /// One 24 pt swatch; the chosen one wears a white ring.
    private func swatch(_ hex: String) -> some View {
        let isSelected = settings.themeColor.caseInsensitiveCompare(hex) == .orderedSame
        return Button {
            settings.themeColor = hex
        } label: {
            Circle()
                .fill(Color(nsColor: NSColor(hex: hex) ?? .white))
                .frame(width: 24, height: 24)
                .overlay {
                    if isSelected {
                        Circle().strokeBorder(.white, lineWidth: 2).padding(-4)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Theme colour \(Self.swatchNames[hex] ?? hex)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var themeColor: Binding<Color> {
        Binding(
            get: { Color(nsColor: NSColor(hex: settings.themeColor) ?? .controlAccentColor) },
            set: { settings.themeColor = NSColor($0).hexString }
        )
    }
}
