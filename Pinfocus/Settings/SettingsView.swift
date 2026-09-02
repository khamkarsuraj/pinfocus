import SwiftUI

/// The Settings window in Cobalt: the open pane over the dimmed cobalt backdrop, with the pill tab bar
/// at the foot (General, Timer, Sounds, Pins, Appearance, About). The window is dark glass whatever the
/// system appearance, and its title bar is clear so the backdrop runs to the top edge. There is no
/// Shortcuts pane, since the app has no shortcuts. Every control is bound to `SettingsStore` and applies
/// live; there is no Save button. The last pane opened is remembered.
struct SettingsView: View {
    /// The size below the title bar. Taller panes scroll above the tab bar.
    static let size = CGSize(width: 840, height: 612)

    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        VStack(spacing: 18) {
            SettingsPane(tab: settings.lastSettingsTab)
            SettingsTabBar(selection: $settings.lastSettingsTab)
        }
        .padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(CobaltBackground(dimmed: true))
        .environment(\.colorScheme, .dark)
        .background(CobaltWindow())
    }
}

/// The pane a tab opens.
struct SettingsPane: View {
    let tab: SettingsTab

    var body: some View {
        switch tab {
        case .general: GeneralSettingsView()
        case .timer: TimerSettingsView()
        case .pins: PinsSettingsView()
        case .appearance: AppearanceSettingsView()
        case .sounds: SoundsSettingsView()
        case .about: AboutSettingsView()
        }
    }
}

/// Makes the Settings window Cobalt's: a clear title bar with no title over full-height content, always
/// in the dark appearance. The Settings scene has no modifier for these, so the window is set directly
/// once the view is in it.
private struct CobaltWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        WindowObserver()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowObserver: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

/// Launch at login, Dock icon, menu bar only: how the app sits in the system. Nothing else (#94).
struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginController

    var body: some View {
        CobaltPane(title: "How Pinfocus runs.", subtitle: "Start-up and where the app shows itself.") {
            CobaltGlyphHero(symbol: "slider.horizontal.3")
        } rows: {
            CobaltToggleRow(
                symbol: "rectangle.portrait.and.arrow.right",
                title: "Launch at login",
                subtitle: "Starts Pinfocus when you log in. The chip appears; no window opens.",
                isOn: launchAtLoginBinding,
                hint: "Adds or removes Pinfocus as a login item"
            )
            if let message = launchAtLogin.message {
                HStack(alignment: .firstTextBaseline) {
                    Label(message.text, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12))
                        .foregroundStyle(Cobalt.secondaryText)
                    Spacer()
                    Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                        .buttonStyle(CobaltPillButtonStyle(height: 28))
                }
                .padding(.horizontal, 4)
            }
            CobaltToggleRow(
                symbol: "dock.rectangle",
                title: "Show Dock icon",
                subtitle: "Shows Pinfocus in the Dock and the app switcher.",
                isOn: $settings.showDockIcon
            )
            .disabled(settings.menuBarOnly)
            CobaltToggleRow(
                symbol: "menubar.rectangle",
                title: "Menu bar only",
                subtitle: "Hides pins and the Dock icon. Just the chip.",
                isOn: $settings.menuBarOnly
            )
        }
        .onAppear(perform: launchAtLogin.refresh)
    }

    /// The system's answer, not the cached setting: see `LaunchAtLoginController`.
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) })
    }
}

/// Software updates, onboarding again, and the version line: the app's housekeeping (#94).
struct AboutSettingsView: View {
    @EnvironmentObject private var onboarding: OnboardingController
    @EnvironmentObject private var updates: SoftwareUpdates

    var body: some View {
        Form {
            // One row in both builds. The App Store build opens the App Store; the direct build checks
            // through Sparkle and can turn its daily background check off.
            Section {
                LabeledContent {
                    Button("Check for Updates…", action: updates.check)
                        .accessibilityHint(
                            updates.channel == .appStore
                                ? "Opens the Updates page in the App Store"
                                : "Checks the Pinfocus website for a newer version"
                        )
                } label: {
                    Text("Software updates")
                    Text(updatesSubtitle)
                }
                if updates.channel == .direct {
                    Toggle(isOn: $updates.checksAutomatically) {
                        Text("Check automatically")
                        Text("Once a day, in the background. You choose whether to install.")
                    }
                    .accessibilityHint("Turns the daily update check off or on")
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
        .onAppear(perform: updates.refresh)
    }

    private var updatesSubtitle: String {
        switch updates.channel {
        case .appStore:
            "Delivered by the Mac App Store."
        case .direct:
            if let date = updates.lastChecked {
                "Last checked \(date.formatted(.relative(presentation: .named)))."
            } else {
                "Not checked yet."
            }
        }
    }

    static let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2"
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
