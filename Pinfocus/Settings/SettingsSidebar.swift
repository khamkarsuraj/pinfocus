import SwiftUI

/// The Settings window's tabs, in display order. The last one opened is remembered (#22) in
/// `SettingsStore.lastSettingsTab`.
enum SettingsTab: String, Codable, CaseIterable, Sendable {
    case general
    case timer
    case pins
    case appearance
    case sounds
    case sync
    case about
}

/// How each pane appears in the Settings sidebar: its title and its coloured icon (Screens › Settings).
extension SettingsTab {
    var title: String {
        switch self {
        case .general: "General"
        case .timer: "Timer"
        case .pins: "Pins"
        case .appearance: "Appearance"
        case .sounds: "Sounds"
        case .sync: "Sync"
        case .about: "About"
        }
    }

    /// The SF Symbol drawn in white on the icon.
    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .timer: "timer"
        case .pins: "pin.fill"
        case .appearance: "circle.lefthalf.filled"
        case .sounds: "speaker.wave.2.fill"
        case .sync: "icloud.fill"
        case .about: "info.circle.fill"
        }
    }

    /// The icon's fill, the colours the screens use.
    var tint: Color {
        switch self {
        case .general: .gray
        case .timer: .orange
        case .pins: .blue
        case .appearance: .purple
        case .sounds: .pink
        case .sync: .cyan
        case .about: .indigo
        }
    }
}

/// A group of rows in the sidebar, under an optional header, as System Settings groups its panes.
struct SettingsSection: Identifiable, Equatable {
    let title: String?
    let tabs: [SettingsTab]

    var id: String { title ?? tabs.map(\.rawValue).joined(separator: "+") }

    /// The sidebar from top to bottom. Every pane appears exactly once. General stands alone at the top,
    /// as in System Settings; the rest sit under a header.
    static let sidebar: [SettingsSection] = [
        SettingsSection(title: nil, tabs: [.general]),
        SettingsSection(title: "Focus", tabs: [.timer, .sounds]),
        SettingsSection(title: "On screen", tabs: [.pins, .appearance]),
        SettingsSection(title: "Devices", tabs: [.sync]),
        SettingsSection(title: "App", tabs: [.about]),
    ]
}

/// The coloured rounded square in front of each sidebar row: a white symbol on the pane's colour.
struct SettingsIcon: View {
    let tab: SettingsTab
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: tab.symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tab.tint.gradient, in: RoundedRectangle(cornerRadius: size / 4, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The panes visited, for the toolbar's back and forward arrows. Going somewhere new clears forward, as
/// in a browser or System Settings.
struct SettingsHistory: Equatable {
    private(set) var back: [SettingsTab] = []
    private(set) var forward: [SettingsTab] = []

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    /// Records a move from `current` to `next` chosen in the sidebar.
    mutating func visit(_ next: SettingsTab, from current: SettingsTab) {
        guard next != current else { return }
        back.append(current)
        forward.removeAll()
    }

    /// The pane before `current`, or nil when there is none.
    mutating func goBack(from current: SettingsTab) -> SettingsTab? {
        guard let previous = back.popLast() else { return nil }
        forward.append(current)
        return previous
    }

    /// The pane `goBack` left, or nil when there is none.
    mutating func goForward(from current: SettingsTab) -> SettingsTab? {
        guard let next = forward.popLast() else { return nil }
        back.append(current)
        return next
    }
}

/// The sidebar list: one row per pane with its icon, grouped by `SettingsSection.sidebar`.
struct SettingsSidebar: View {
    @Binding var selection: SettingsTab?

    var body: some View {
        List(selection: $selection) {
            ForEach(SettingsSection.sidebar) { section in
                if let title = section.title {
                    Section(title) { rows(section.tabs) }
                } else {
                    rows(section.tabs)
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func rows(_ tabs: [SettingsTab]) -> some View {
        ForEach(tabs, id: \.self) { tab in
            Label {
                Text(tab.title)
            } icon: {
                SettingsIcon(tab: tab)
            }
            .tag(tab)
        }
    }
}
