import PinfocusCore
import SwiftUI

/// The compact popover under the chip (FR-19, Screens › Chip popover): phase and round, the time, Start/Pause,
/// Restart and Skip, the two pin toggles, then Settings… and Quit. Everything else lives in Settings (design principle 5).
///
/// Like the pin, it renders `remaining(at: engine.tickDate)` and redraws only when the engine publishes.
struct PopoverView: View {
    static let width: CGFloat = 260

    @ObservedObject var engine: TimerEngine
    @ObservedObject var settings: SettingsStore
    /// Closes the popover; used after Settings… and Quit.
    var dismiss: @MainActor () -> Void = {}
    var openSettings: @MainActor () -> Void = PinMenu.showSettingsWindow

    private var remaining: TimeInterval { engine.remaining(at: engine.tickDate) }
    private var isPaused: Bool { engine.state == .paused }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Text(PinTimeFormatter.clock(remaining))
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Remaining time")
                .accessibilityValue(spokenTime)
            controls
            Divider()
            toggles
            Divider()
            footer
        }
        .padding(16)
        .frame(width: Self.width)
        .tint(Color(nsColor: settings.accentColor))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(isPaused ? "Paused" : engine.phase.displayName)
                    .font(.headline)
                Spacer()
                Text("Round \(engine.round) of \(engine.roundsPerSet)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            // A timer another Mac controls (#106). Any control below takes it over.
            if let controller = engine.remoteController {
                Label("Synced from \(controller)", systemImage: "icloud")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Start/Pause/Resume, Restart and Skip in one row at 2 : 1 : 1 of the width (#86). The two small
    /// buttons are icons with tooltips; VoiceOver reads their labels.
    private var controls: some View {
        HStack(spacing: 8) {
            Button(action: engine.toggle) {
                Label(primaryTitle, systemImage: engine.state == .running ? "pause.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(primaryAccessibilityLabel)
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                Button(action: engine.restart) {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .help("Restart this phase from the beginning")
                .accessibilityLabel("Restart phase")

                Button(action: engine.skip) {
                    Image(systemName: "forward.end.fill")
                        .frame(maxWidth: .infinity)
                }
                .help("Skip to the next phase")
                .accessibilityLabel("Skip phase")
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    private var toggles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show pins", isOn: $settings.pinsVisible)
                .accessibilityHint("Shows or hides the floating timer on your displays")
            Toggle("All displays", isOn: $settings.showOnAllDisplays)
                .accessibilityHint("Shows a pin on every display, or only the one with the menu bar")
            if settings.menuBarOnly {
                Text("Menu bar only is on (Settings › General), so pins stay hidden.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(settings.menuBarOnly)
    }

    private var footer: some View {
        HStack {
            Button("Settings…") {
                // Settings first so the app still has a window when the popover's close hands activation back.
                openSettings()
                dismiss()
            }
            Spacer()
            Button("Quit Pinfocus") {
                dismiss()
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .font(.callout)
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
