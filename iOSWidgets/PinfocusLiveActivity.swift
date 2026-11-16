import ActivityKit
import PinfocusCore
import SwiftUI
import WidgetKit

/// The Lock Screen banner and the Dynamic Island (#108). The countdown is a system timer text over the
/// snapshot's end date, so it ticks without the app; paused shows the frozen time.
struct PinfocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PinfocusActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseLabel(state: context.state)
                        .font(.headline)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Round \(context.state.round) of \(context.state.roundsPerSet)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    CountdownText(state: context.state)
                        .font(.system(size: 36, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Label("Synced from \(context.attributes.controllerName)", systemImage: "icloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                // As tight as the Clock timer: a 14 pt ring and the digits, nothing reserved around them.
                PhaseRing(state: context.state)
                    .frame(width: 14, height: 14)
            } compactTrailing: {
                CountdownText(state: context.state)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                    .frame(maxWidth: 44)
            } minimal: {
                PhaseRing(state: context.state)
                    .frame(width: 14, height: 14)
            }
        }
    }
}

/// The Lock Screen banner: the whole platter is the progress bar. The ring colour fills it from the left
/// as the phase runs. The name is centred on top; the round and the phase length sit at the bottom left,
/// the countdown large at the bottom right. No phase label: the colour says focus or break (softened),
/// and grey says paused.
///
/// Kept to plain stacks and spacers on purpose: a `fixedSize` on the system countdown text and an
/// infinite-width frame both stopped the Lock Screen presentation from rendering at all (the Dynamic
/// Island, which uses other views, kept working).
private struct LockScreenView: View {
    let context: ActivityViewContext<PinfocusActivityAttributes>

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                Image(systemName: "pin.fill")
                    .font(.caption2.weight(.bold))
                Text("PINFOCUS")
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.state.state == .idle ? "Ready" : roundAndLength)
                        .monospacedDigit()
                    Text(context.state.state == .paused ? "Paused" : context.attributes.controllerName)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Spacer(minLength: 0)
                CountdownText(state: context.state, alignment: .trailing)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(context.state.state == .running ? .primary : .secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background { FillBand(state: context.state) }
        .clipped()
        .accessibilityElement(children: .combine)
    }

    /// "Round 2 of 4 · 25:00"
    private var roundAndLength: String {
        "Round \(context.state.round) of \(context.state.roundsPerSet) · \(PinTimeFormatter.clock(context.state.phaseDuration))"
    }

    private var tint: Color {
        AccentColor.ringColor(context.state.accentHex, phase: context.state.phase, state: context.state.state)
    }
}

/// The band behind the banner: a linear progress bar stretched to the platter's height. The system
/// animates it from the phase's end date while running; paused and idle draw the frozen fraction. The
/// stretch overflows the bar's own frame on purpose; the banner clips it to the platter.
private struct FillBand: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        Group {
            if let countdown = state.countdown {
                ProgressView(timerInterval: countdown, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            } else {
                ProgressView(value: elapsedFraction)
            }
        }
        .progressViewStyle(.linear)
        .tint(tint.opacity(0.55))
        .frame(height: 4)
        .scaleEffect(x: 1.02, y: 60, anchor: .center)
    }

    private var elapsedFraction: Double {
        guard state.phaseDuration > 0, let remaining = state.pausedRemaining else { return 0 }
        return min(1, max(0, 1 - remaining / state.phaseDuration))
    }

    private var tint: Color {
        AccentColor.ringColor(state.accentHex, phase: state.phase, state: state.state)
    }
}

/// "Focus", "Short break", "Paused" or "Ready".
private struct PhaseLabel: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        switch state.state {
        case .paused: Text("Paused")
        case .idle: Text("Ready")
        case .running: Text(state.phase.displayName)
        }
    }
}

/// The live countdown while running; the frozen time otherwise.
private struct CountdownText: View {
    let state: PinfocusActivityAttributes.ContentState
    /// The system timer text takes all the width it is offered and places its digits by this.
    var alignment: TextAlignment = .trailing

    var body: some View {
        if let countdown = state.countdown {
            Text(timerInterval: countdown, countsDown: true)
                .multilineTextAlignment(alignment)
        } else {
            Text(state.staticTime)
        }
    }
}

/// A ring that fills as the phase runs, in the phase's colour. The system animates it while running.
private struct PhaseRing: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        if let countdown = state.countdown {
            ProgressView(timerInterval: countdown, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.circular)
                .tint(tint)
        } else {
            Circle()
                .stroke(tint.opacity(state.state == .paused ? 0.5 : 1), lineWidth: 3)
        }
    }

    private var tint: Color {
        AccentColor.ringColor(state.accentHex, phase: state.phase, state: state.state)
    }
}
