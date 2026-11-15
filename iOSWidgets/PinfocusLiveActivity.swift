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
                PhaseRing(state: context.state)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
            } compactTrailing: {
                CountdownText(state: context.state)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .frame(minWidth: 48)
                    .padding(.trailing, 2)
            } minimal: {
                PhaseRing(state: context.state)
                    .frame(width: 18, height: 18)
            }
        }
    }
}

/// The Lock Screen banner: ring, phase, round and the countdown.
private struct LockScreenView: View {
    let context: ActivityViewContext<PinfocusActivityAttributes>

    var body: some View {
        HStack(spacing: 16) {
            PhaseRing(state: context.state)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                PhaseLabel(state: context.state)
                    .font(.headline)
                Text("Round \(context.state.round) of \(context.state.roundsPerSet) · \(context.attributes.controllerName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            CountdownText(state: context.state)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(context.state.state == .paused ? .secondary : .primary)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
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
        state.phase.isBreak ? .green : .accentColor
    }
}
