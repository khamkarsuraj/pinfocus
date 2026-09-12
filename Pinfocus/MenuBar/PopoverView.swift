import SwiftUI

/// The compact popover under the chip (FR-19), in Cobalt: phase and round, the time in heavy digits, the
/// Start/Pause pill with Restart and Skip, the two pin toggles, then Settings and Quit. Everything else
/// lives in Settings (design principle 5). It is dark glass whatever the system appearance.
///
/// Like the pin, it renders `remaining(at: engine.tickDate)` and redraws only when the engine publishes.
struct PopoverView: View {
    static let width: CGFloat = 300
    /// The night tint of the glass, also laid behind the popover's arrow by `MenuBarController`.
    static let tint = NSColor(srgbRed: 8 / 255, green: 12 / 255, blue: 48 / 255, alpha: 0.62)

    @ObservedObject var engine: TimerEngine
    @ObservedObject var settings: SettingsStore
    /// Closes the popover; used after Settings and Quit.
    var dismiss: @MainActor () -> Void = {}
    var openSettings: @MainActor () -> Void = PinMenu.showSettingsWindow
    /// Off when the host tints the whole popover, arrow included.
    var drawsTint = true

    private var remaining: TimeInterval { engine.remaining(at: engine.tickDate) }
    private var isPaused: Bool { engine.state == .paused }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Text(PinTimeFormatter.clock(remaining))
                .font(Cobalt.headline(52))
                .monospacedDigit()
                .kerning(-1.5)
                .foregroundStyle(isPaused ? Cobalt.text.opacity(0.55) : Cobalt.text)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Remaining time")
                .accessibilityValue(spokenTime)
            controls
            divider
            toggles
            divider
            footer
        }
        .padding(18)
        .frame(width: Self.width)
        .background(drawsTint ? Color(nsColor: Self.tint) : .clear)
        .environment(\.colorScheme, .dark)
        .environment(\.isOnCobaltGlass, true)
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.12))
            .frame(height: 1)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(isPaused ? "Paused" : engine.phase.displayName)
                .font(Cobalt.headline(15))
                .foregroundStyle(Cobalt.text)
            Spacer()
            Text("Round \(engine.round) of \(engine.roundsPerSet)")
                .font(.system(size: 12))
                .foregroundStyle(Cobalt.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    /// Start/Pause/Resume, Restart and Skip in one row at 2 : 1 : 1 of the width (#86). The pill takes the
    /// ring colour from Settings › Appearance. The two small buttons are icons with tooltips; VoiceOver
    /// reads their labels.
    private var controls: some View {
        HStack(spacing: 8) {
            Button(action: engine.toggle) {
                Label(primaryTitle, systemImage: engine.state == .running ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CobaltPrimaryButtonStyle(
                fill: Color(nsColor: settings.accentColor),
                label: Cobalt.onAccent(settings.accentColor),
                height: 40,
                padding: 0
            ))
            .accessibilityLabel(primaryAccessibilityLabel)
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                Button(action: engine.restart) {
                    Image(systemName: "backward.end.fill")
                }
                .help("Restart this phase from the beginning")
                .accessibilityLabel("Restart phase")

                Button(action: engine.skip) {
                    Image(systemName: "forward.end.fill")
                }
                .help("Skip to the next phase")
                .accessibilityLabel("Skip phase")
            }
            .buttonStyle(CobaltRoundButtonStyle(size: 40, fillsWidth: true))
            .frame(maxWidth: .infinity)
        }
    }

    private var toggles: some View {
        VStack(alignment: .leading, spacing: 0) {
            toggleRow("Show pins", isOn: $settings.pinsVisible, hint: "Shows or hides the floating timer on your displays")
            toggleRow(
                "All displays",
                isOn: $settings.showOnAllDisplays,
                hint: "Shows a pin on every display, or only the one with the menu bar"
            )
            if settings.menuBarOnly {
                Text("Menu bar only is on (Settings › General), so pins stay hidden.")
                    .font(.system(size: 11))
                    .foregroundStyle(Cobalt.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .disabled(settings.menuBarOnly)
    }

    /// The label on the left and the check toggle at the trailing edge, one under the other.
    private func toggleRow(_ title: String, isOn: Binding<Bool>, hint: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Cobalt.text)
            Spacer()
            Toggle(title, isOn: isOn)
                .toggleStyle(CobaltCheckToggleStyle())
                .accessibilityHint(hint)
        }
        .frame(height: 32)
    }

    private var footer: some View {
        HStack {
            Button("Settings") {
                // Settings first so the app still has a window when the popover's close hands activation back.
                openSettings()
                dismiss()
            }
            Spacer()
            Button("Quit") {
                dismiss()
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(CobaltGhostButtonStyle(height: 28, padding: 10))
        .padding(.horizontal, -10)
    }

    /// "Start focus" / "Start break" when idle, "Pause" while running, "Resume" when paused.
    private var primaryTitle: String {
        StatusMenu.toggleTitle(phase: engine.phase, state: engine.state)
    }

    private var primaryAccessibilityLabel: String {
        switch engine.state {
        case .idle: "Start timer"
        case .running: "Pause timer"
        case .paused: "Resume timer"
        }
    }

    private var spokenTime: String {
        ChipContent.accessibilityValue(phase: engine.phase, state: engine.state, remaining: remaining)
    }
}
