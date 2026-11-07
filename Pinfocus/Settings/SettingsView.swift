import SwiftUI

/// The Settings window (Screens › Settings). General and Appearance landed with the menu bar (M3);
/// Timer, Pins and Sounds follow in M4 (#22). Every control is bound to `SettingsStore` and applies live.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
        }
        .frame(width: 480)
    }
}

struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        Form {
            Toggle(isOn: $settings.showDockIcon) {
                Text("Show Dock icon")
                Text("Shows Pinfocus in the Dock and the app switcher.")
            }
            .disabled(settings.menuBarOnly)
            Toggle(isOn: $settings.menuBarOnly) {
                Text("Menu bar only")
                Text("Hides pins and the Dock icon. Just the chip.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AppearanceSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                Picker("Ring and control colour", selection: $settings.accentColorMode) {
                    Text("System accent").tag(AccentColorMode.systemAccent)
                    Text("Pinfocus theme").tag(AccentColorMode.theme)
                }
                .pickerStyle(.segmented)
                ColorPicker("Theme colour", selection: themeColor, supportsOpacity: false)
                    .disabled(settings.accentColorMode != .theme)
                if settings.accentColorMode == .theme, !ThemeColorContrast.isLegible(settings.themeColor) {
                    Label(
                        "This colour is hard to see on a light or dark pin. Try a darker or more saturated one.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Pins and the popover only. The menu bar chip stays monochrome, as menu bar extras should.")
            }
            Section {
                LabeledContent("Light / dark", value: "Follows the system")
            }
        }
        .formStyle(.grouped)
    }

    private var themeColor: Binding<Color> {
        Binding(
            get: { Color(nsColor: NSColor(hex: settings.themeColor) ?? .controlAccentColor) },
            set: { settings.themeColor = NSColor($0).hexString }
        )
    }
}
