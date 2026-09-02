import AppKit
import Combine
import SwiftUI

extension PinSize {
    /// Panel size per `PinSize`. Regular was widened from the PRD's 200 pt to 240 pt in the spike (#4)
    /// so the hover controls never crowd a 26 pt "24:13". Mini (#88) holds an 18 pt time and nothing else.
    var dimensions: NSSize {
        switch self {
        case .mini: NSSize(width: 88, height: 36)
        case .compact: NSSize(width: 120, height: 48)
        case .regular: NSSize(width: 240, height: 72)
        }
    }

    /// Mini is a capsule; the other sizes keep the surface's own rounded corners.
    var cornerRadius: CGFloat? {
        self == .mini ? dimensions.height / 2 : nil
    }

    var timeFontSize: CGFloat {
        switch self {
        case .mini: 18
        case .compact: 20
        case .regular: 26
        }
    }
}

/// The SwiftUI view inside each pin (FR-6). Observes `TimerEngine` and renders remaining time and a
/// progress ring; the regular size shows play/pause and skip on hover, and mini drops the ring (#88).
///
/// The view has no timer of its own: it redraws when the engine publishes a tick (once per second while
/// running) or a control changes state, so an idle or paused pin costs nothing (NFR CPU).
///
/// Follows the "Pins — Liquid Glass" and "Materials" design pages: Liquid Glass on macOS 26 with
/// 22 pt corners, `.hudWindow` material with 16 pt corners before that. Regular is 240×72 pt (widened
/// from the PRD's 200 so the hover controls never crowd the time), compact 120×48 pt, mini an 88×36 pt capsule.
struct PinView: View {
    @ObservedObject var engine: TimerEngine
    @ObservedObject var settings: SettingsStore
    var size: PinSize = .regular
    /// Draws the Reduce Transparency surface regardless of the system setting (snapshot renders).
    var solidSurface = false

    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isPaused: Bool { engine.state == .paused }
    private var isRegular: Bool { size == .regular }
    private var isMini: Bool { size == .mini }
    private var remaining: TimeInterval { engine.remaining(at: engine.tickDate) }

    var body: some View {
        HStack(spacing: isRegular ? 12 : 8) {
            if isMini {
                // No ring: the time sits centred between the two spacers.
                Spacer(minLength: 0)
            } else {
                PinProgressRing(
                    progress: progress,
                    state: engine.state,
                    isBreak: engine.phase.isBreak,
                    accent: Color(nsColor: settings.accentColor)
                )
                    .frame(width: isRegular ? 40 : 30, height: isRegular ? 40 : 30)
                    // Design principle 4: the ring colour crossfades over 300 ms on a phase change.
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: engine.phase)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: engine.state)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(timeString)
                    .font(.system(size: size.timeFontSize, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .kerning(-0.5)
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .accessibilityLabel("Remaining time")
                    .accessibilityValue(spokenTime)
                if isRegular {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, isRegular ? 14 : 10)
        // Controls sit over the right edge on hover; the row itself never reflows, so the time never truncates.
        .overlay(alignment: .trailing) {
            if isRegular && isHovering {
                HStack(spacing: 4) {
                    PinControlButton(
                        systemName: engine.state == .running ? "pause.fill" : "play.fill",
                        label: primaryActionLabel,
                        action: engine.toggle
                    )
                    PinControlButton(systemName: "forward.end.fill", label: "Skip phase", action: engine.skip)
                }
                .padding(.trailing, 10)
                .transition(.opacity)
            }
        }
        .frame(width: size.dimensions.width, height: size.dimensions.height)
        .modifier(PinSurface(forceSolid: solidSurface, cornerRadius: size.cornerRadius))
        .opacity(isPaused ? 0.72 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isHovering)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(subtitle)
        // The buttons only exist while the pointer hovers, so VoiceOver gets the same two actions on the
        // pin itself (VO-Command-Space), on both sizes (#28).
        .accessibilityAction(named: Text(primaryActionLabel), engine.toggle)
        .accessibilityAction(named: Text("Skip phase"), engine.skip)
    }

    /// "Start timer", "Pause timer" or "Resume timer", for the hover button and the VoiceOver action alike.
    private var primaryActionLabel: String {
        switch engine.state {
        case .running: "Pause timer"
        case .paused: "Resume timer"
        case .idle: "Start timer"
        }
    }

    /// Elapsed fraction of the current phase, 0 to 1. The ring fills as time passes.
    private var progress: Double {
        Self.progress(remaining: remaining, duration: engine.currentPhaseDuration)
    }

    static func progress(remaining: TimeInterval, duration: TimeInterval) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / duration))
    }

    private var timeString: String {
        PinTimeFormatter.clock(remaining)
    }

    /// "12 minutes 30 seconds remaining, Focus"
    private var spokenTime: String {
        "\(PinTimeFormatter.spoken(remaining)) remaining, \(isPaused ? "paused" : engine.phase.displayName)"
    }

    private var subtitle: String { Self.subtitle(for: engine) }

    /// "Focus · 2 of 4", "Short break", "Paused": the line under the time.
    static func subtitle(for engine: TimerEngine) -> String {
        if engine.state == .paused { return "Paused" }
        switch engine.phase {
        case .focus: return "Focus · \(engine.round) of \(engine.roundsPerSet)"
        case .shortBreak, .longBreak: return engine.phase.displayName
        }
    }
}

/// Ring with a 3.5 pt track at 12 % primary and accent progress with round caps starting at 12 o'clock.
/// Break uses a softer accent; paused uses grey with pause bars in the centre. `accent` is the system
/// accent or the theme colour from Settings › Appearance (FR-17).
struct PinProgressRing: View {
    let progress: Double
    let state: TimerState
    let isBreak: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if state == .paused {
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 1).frame(width: 3, height: 12)
                    RoundedRectangle(cornerRadius: 1).frame(width: 3, height: 12)
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(1.75)
        .accessibilityHidden(true)
    }

    private var ringColor: Color {
        switch state {
        case .paused: Color(nsColor: .secondaryLabelColor)
        case .idle, .running: isBreak ? accent.opacity(0.45) : accent
        }
    }
}

/// 26 pt round control that sits over the pin's right edge. Plain translucent fill, never a second material.
private struct PinControlButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.primary)
                .frame(width: 26, height: 26)
                .background(.background.opacity(0.5), in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The pin's surface. Liquid Glass (22 pt) on macOS 26, `.hudWindow` behind-window material (16 pt)
/// on macOS 13–15, a solid system background when Reduce Transparency is on, and a 1.5 pt border
/// when Increase Contrast is on. The pointer countdown (#75) wears the same surface as a capsule.
struct PinSurface: ViewModifier {
    var forceSolid = false
    /// Replaces the pin's corner radius; half the height makes a capsule.
    var cornerRadius: CGFloat?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var radius: CGFloat {
        if let cornerRadius { return cornerRadius }
        if #available(macOS 26, *) { return 22 } else { return 16 }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        surface(content, in: shape)
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.primary, lineWidth: 1.5)
                }
            }
            .clipShape(shape)
    }

    @ViewBuilder
    private func surface(_ content: Content, in shape: RoundedRectangle) -> some View {
        if reduceTransparency || forceSolid {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        }
    }
}

/// `NSVisualEffectView` bridge for the pre-26 fallback material.
private struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
