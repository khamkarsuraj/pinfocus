import SwiftUI

/// Settings › Sounds (FR-21 to FR-23, #43). The two sounds and their Preview buttons, the app's own
/// volume, Mute and the end-of-phase tick, with the pointer countdown (#75) beside the tick since both warn
/// that a phase is running out. Each is a three-way Off | 5 sec | 10 sec control (the last 5 or 10 seconds
/// of a phase). Do Not Disturb is 1.1 (FR-24): named in the footer, not yet a control.
struct SoundsSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var player: SoundPlayer

    var body: some View {
        CobaltPane(
            title: "Hear the change.",
            subtitle: "What plays when a phase ends, and the warnings before it does."
        ) {
            EmptyView()
        } rows: {
            soundRow("timer", "Focus ends", selection: $settings.focusEndSound, previewLabel: "Preview focus sound")
            soundRow("cup.and.saucer", "Break ends", selection: $settings.breakEndSound, previewLabel: "Preview break sound")
            CobaltRow(symbol: "speaker.wave.2", title: "Volume") {
                // The speaker glyphs sit beside the slider rather than as its min/max labels: as labels
                // they surface to VoiceOver as two unlabelled buttons, whatever `accessibilityHidden` says.
                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill").accessibilityHidden(true)
                    Slider(value: $settings.volume, in: 0...1)
                        .tint(.white)
                        .frame(width: 150)
                        .accessibilityLabel("Volume")
                        .accessibilityValue("\(Int((settings.volume * 100).rounded())) percent")
                    Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                }
                .font(.system(size: 12))
                .foregroundStyle(Cobalt.secondaryText)
                .padding(.trailing, 6)
            }
            CobaltToggleRow(
                symbol: "speaker.slash",
                title: "Mute",
                subtitle: "Independent of system volume. Preview still plays.",
                isOn: $settings.muted
            )
            countdownRow(
                "metronome",
                "Gentle tick as a phase ends",
                "A soft tick each second, at the volume above.",
                selection: $settings.tickChoice
            )
            countdownRow(
                "cursorarrow.rays",
                "Countdown beside the pointer",
                "Before a break starts or ends, on any screen.",
                selection: $settings.pointerCountdownChoice
            )
        } footer: {
            Text("Respect Do Not Disturb arrives in 1.1.")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A title with Off | 5 sec | 10 sec on the right; `detail` is the tooltip.
    private func countdownRow(
        _ symbol: String,
        _ title: String,
        _ detail: String,
        selection: Binding<CountdownChoice>
    ) -> some View {
        CobaltRow(symbol: symbol, title: title) {
            CobaltSegmented(
                title: title,
                selection: selection,
                options: CountdownChoice.allCases.map { .init(value: $0, title: $0.shortName, spoken: $0.spokenName) }
            )
        }
        .help(detail)
    }

    private func soundRow(
        _ symbol: String,
        _ title: String,
        selection: Binding<SoundChoice>,
        previewLabel: String
    ) -> some View {
        CobaltRow(symbol: symbol, title: title) {
            HStack(spacing: 8) {
                CobaltMenuPicker(
                    title: title,
                    selection: selection,
                    options: SoundChoice.allCases.map { ($0, $0.displayName) }
                )
                Button {
                    player.preview(selection.wrappedValue)
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(CobaltRoundButtonStyle())
                .disabled(selection.wrappedValue == .none)
                .help("Play at the current volume")
                .accessibilityLabel(previewLabel)
            }
        }
    }
}
