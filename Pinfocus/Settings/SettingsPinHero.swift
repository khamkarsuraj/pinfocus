import SwiftUI

/// The pin floating at the top of the Timer, Pins and Appearance panes: the live timer as the regular
/// pin shows it, in the ring colour chosen in Appearance. Decorative, so VoiceOver skips it.
struct SettingsPinHero: View {
    @EnvironmentObject private var engine: TimerEngine
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        let remaining = engine.remaining(at: engine.tickDate)
        HStack(spacing: 12) {
            PinProgressRing(
                progress: PinView.progress(remaining: remaining, duration: engine.currentPhaseDuration),
                state: engine.state,
                isBreak: engine.phase.isBreak,
                accent: Color(nsColor: settings.accentColor)
            )
            .frame(width: 36, height: 36)
            Text(PinTimeFormatter.clock(remaining))
                .font(.system(size: 22, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Cobalt.text)
            Text(PinView.subtitle(for: engine))
                .font(.system(size: 12))
                .foregroundStyle(Cobalt.secondaryText)
        }
        .padding(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 18))
        .cobaltGlass(in: Capsule(), fill: 0.14, border: 0.22)
        .shadow(color: Color(cobaltHex: 0x04083C).opacity(0.45), radius: 20, y: 16)
        .modifier(CobaltFloat())
        .accessibilityHidden(true)
    }
}
