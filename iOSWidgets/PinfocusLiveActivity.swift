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

/// The Lock Screen banner, laid out like a timer: the app's name on top, the countdown large in the
/// middle, the phase's full length under it, and a bar that fills as the phase runs.
private struct LockScreenView: View {
    let context: ActivityViewContext<PinfocusActivityAttributes>

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "pin.fill")
                    .font(.caption2.weight(.bold))
                Text("PINFOCUS")
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
            }
            .foregroundStyle(tint)
            CountdownText(state: context.state)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(context.state.state == .paused ? .secondary : .primary)
            Text(PinTimeFormatter.clock(context.state.phaseDuration))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            PhaseBar(state: context.state)
                .frame(height: 6)
                .padding(.top, 4)
            HStack {
                PhaseLabel(state: context.state)
                Spacer()
                Text("Round \(context.state.round) of \(context.state.roundsPerSet) · \(context.attributes.controllerName)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }

    private var tint: Color {
        AccentColor.ringColor(context.state.accentHex, phase: context.state.phase, state: context.state.state)
    }
}

/// A bar that fills as the phase runs, in the phase's colour; frozen while paused.
private struct PhaseBar: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        if let countdown = state.countdown {
            ProgressView(timerInterval: countdown, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.linear)
                .tint(tint)
        } else {
            ProgressView(value: elapsedFraction)
                .progressViewStyle(.linear)
                .tint(tint)
        }
    }

    private var elapsedFraction: Double {
        guard state.phaseDuration > 0, let remaining = state.pausedRemaining else { return 0 }
        return min(1, max(0, 1 - remaining / state.phaseDuration))
    }

    private var tint: Color {
        AccentColor.ringColor(state.accentHex, phase: state.phase, state: state.state)
    }
}

/// "Focus", "Short break" or "Paused".
private struct PhaseLabel: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        Text(state.state == .paused ? "Paused" : state.phase.displayName)
    }
}

/// The live countdown while running; the frozen time otherwise.
private struct CountdownText: View {
    let state: PinfocusActivityAttributes.ContentState

    var body: some View {
        if let countdown = state.countdown {
            Text(timerInterval: countdown, countsDown: true)
                .multilineTextAlignment(.trailing)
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
