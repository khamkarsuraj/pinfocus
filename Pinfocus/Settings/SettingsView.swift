import SwiftUI

/// The Settings window (Screens › Settings, #22): General, Timer, Pins, Appearance and Sounds. There is
/// no Shortcuts tab, since the app has no shortcuts. Every control is bound to `SettingsStore` and applies
/// live; there is no Save button. The last tab opened is remembered.
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        TabView(selection: $settings.lastSettingsTab) {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            TimerSettingsView()
                .tabItem { Label("Timer", systemImage: "timer") }
                .tag(SettingsTab.timer)
            PinsSettingsView()
                .tabItem { Label("Pins", systemImage: "pin") }
                .tag(SettingsTab.pins)
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(SettingsTab.appearance)
            SoundsSettingsView()
                .tabItem { Label("Sounds", systemImage: "speaker.wave.2") }
                .tag(SettingsTab.sounds)
        }
        .frame(width: 480)
    }
}

struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginController
    @EnvironmentObject private var onboarding: OnboardingController

    var body: some View {
        Form {
            Section {
                Toggle(isOn: launchAtLoginBinding) {
                    Text("Launch at login")
                    Text("Starts Pinfocus when you log in. The chip appears; no window opens.")
                }
                .accessibilityHint("Adds or removes Pinfocus as a login item")
                if let message = launchAtLogin.message {
                    HStack(alignment: .firstTextBaseline) {
                        Label(message.text, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                            .controlSize(.small)
                    }
                }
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
            Section {
                LabeledContent {
                    Button("Run again…", action: onboarding.present)
                        .accessibilityHint("Opens the onboarding window with your previous answers")
                } label: {
                    Text("Onboarding")
                    Text("Redo the phone-time questions and suggested lengths.")
                }
            } footer: {
                Text("Pinfocus \(Self.version) · No analytics. Everything stays on this Mac.")
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: launchAtLogin.refresh)
    }

    /// The system's answer, not the cached setting: see `LaunchAtLoginController`.
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) })
    }

    static let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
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
