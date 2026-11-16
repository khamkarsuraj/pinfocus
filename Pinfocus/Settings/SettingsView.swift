import SwiftUI

/// The Settings window (Screens › Settings, #22, #73), laid out like System Settings: a sidebar of panes
/// (General; Timer and Sounds; Pins and Appearance; Sync; About) beside the selected one, whose title sits in the
/// toolbar with back and forward arrows. On macOS 26 the sidebar floats as Liquid Glass and the arrows use
/// the glass style; earlier versions draw the same layout on the sidebar material. There is no Shortcuts
/// pane, since the app has no shortcuts. Every control is bound to `SettingsStore` and applies live; there
/// is no Save button. The last pane opened is remembered.
struct SettingsView: View {
    /// The size below the toolbar, as in the screens. Taller panes scroll.
    static let size = CGSize(width: 700, height: 500)
    static let sidebarWidth: CGFloat = 200

    @EnvironmentObject private var settings: SettingsStore
    @State private var history = SettingsHistory()

    var body: some View {
        // The sidebar is the window's only navigation, so it never collapses.
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SettingsSidebar(selection: selection)
                .navigationSplitViewColumnWidth(Self.sidebarWidth)
                .withoutSidebarToggle()
        } detail: {
            SettingsPane(tab: settings.lastSettingsTab)
                .navigationTitle(settings.lastSettingsTab.title)
                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
                        Button(action: goBack) {
                            Label("Back", systemImage: "chevron.left")
                        }
                        .disabled(!history.canGoBack)
                        .help("Back")
                        Button(action: goForward) {
                            Label("Forward", systemImage: "chevron.right")
                        }
                        .disabled(!history.canGoForward)
                        .help("Forward")
                    }
                }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(UnifiedToolbar())
    }

    /// The sidebar shows the stored pane; choosing another records the move for the back arrow.
    private var selection: Binding<SettingsTab?> {
        Binding(
            get: { settings.lastSettingsTab },
            set: { tab in
                guard let tab else { return }
                history.visit(tab, from: settings.lastSettingsTab)
                settings.lastSettingsTab = tab
            }
        )
    }

    private func goBack() {
        if let tab = history.goBack(from: settings.lastSettingsTab) {
            settings.lastSettingsTab = tab
        }
    }

    private func goForward() {
        if let tab = history.goForward(from: settings.lastSettingsTab) {
            settings.lastSettingsTab = tab
        }
    }
}

/// The pane a sidebar row opens.
struct SettingsPane: View {
    let tab: SettingsTab

    var body: some View {
        switch tab {
        case .general: GeneralSettingsView()
        case .timer: TimerSettingsView()
        case .pins: PinsSettingsView()
        case .appearance: AppearanceSettingsView()
        case .sounds: SoundsSettingsView()
        case .sync: SyncSettingsView()
        case .about: AboutSettingsView()
        }
    }
}

/// Gives the window System Settings' single toolbar row, the arrows and the pane title beside the sidebar.
/// The Settings scene uses the preference style instead (a centred title over a second row of items) and
/// ignores `windowToolbarStyle`, so the window is set directly once the view is in it.
private struct UnifiedToolbar: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        WindowObserver()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowObserver: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.toolbarStyle = .unified
        }
    }
}

private extension View {
    /// Removes the toolbar's sidebar button, applied to the sidebar column as SwiftUI requires (macOS 14 and
    /// later; on 13 it stays and does nothing, since the sidebar's visibility is fixed).
    @ViewBuilder func withoutSidebarToggle() -> some View {
        if #available(macOS 14.0, *) {
            toolbar(removing: .sidebarToggle)
        } else {
            self
        }
    }
}

/// Launch at login, Dock icon, menu bar only: how the app sits in the system. Nothing else (#94).
struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginController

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
        }
        .formStyle(.grouped)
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

    static let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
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
