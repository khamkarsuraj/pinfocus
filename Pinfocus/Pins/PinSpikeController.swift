import AppKit
import Combine
import SwiftUI

/// Spike for issue #4: a bare non-activating floating panel, verified by hand over full-screen apps.
/// Launch the app with `--pin-spike` (enabled in the shared scheme) to show it.
/// Replaced by `PinWindowController` in M2; keep it until the spike table on #4 is filled in.
///
/// The view follows the "Pins — Liquid Glass" and "Materials" design pages: regular 200×72 surface,
/// Liquid Glass on macOS 26 with 22 pt corners, `.hudWindow` material with 16 pt corners before that.
@MainActor
final class PinSpikeController {
    /// Candidate sizes from the PRD; the spike decides which to keep. Regular was widened from 200 to 240
    /// so the hover controls never crowd a 26 pt "24:13".
    static let compactSize = NSSize(width: 120, height: 48)
    static let regularSize = NSSize(width: 240, height: 72)

    private let engine: TimerEngine
    private var panel: NSPanel?

    init(engine: TimerEngine) {
        self.engine = engine
    }

    func show() {
        let panel = PinSpikePanel(
            contentRect: NSRect(origin: .zero, size: Self.regularSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        // Floating level; `.statusBar` is the alternative to try if a full-screen app covers it.
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isExcludedFromWindowsMenu = true
        panel.titleVisibility = .hidden
        panel.acceptsMouseMovedEvents = true
        panel.contentView = NSHostingView(rootView: PinSpikeView(engine: engine))

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.maxX - Self.regularSize.width - 24, y: frame.maxY - Self.regularSize.height - 24))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

/// `canBecomeKey` is false so clicks never pull keyboard focus away from the user's app (FR-7).
private final class PinSpikePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - View

private struct PinSpikeView: View {
    @ObservedObject var engine: TimerEngine
    @State private var now = Date()
    @State private var isHovering = false
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isPaused: Bool { engine.state == .paused }

    var body: some View {
        HStack(spacing: 12) {
            PinProgressRing(progress: progress, state: engine.state, isBreak: engine.phase.isBreak)
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 1) {
                Text(timeString)
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .kerning(-0.5)
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        // Controls sit over the right edge on hover; the row itself never reflows, so the time never truncates.
        .overlay(alignment: .trailing) {
            if isHovering {
                HStack(spacing: 4) {
                    PinControlButton(
                        systemName: engine.state == .running ? "pause.fill" : "play.fill",
                        label: engine.state == .running ? "Pause" : "Start",
                        action: engine.toggle
                    )
                    PinControlButton(systemName: "forward.end.fill", label: "Skip", action: engine.skip)
                }
                .padding(.trailing, 10)
                .transition(.opacity)
            }
        }
        .frame(width: PinSpikeController.regularSize.width, height: PinSpikeController.regularSize.height)
        .modifier(PinSurface())
        .opacity(isPaused ? 0.72 : 1)
        .animation(.easeInOut(duration: 0.15), value: isHovering)
        .onHover { isHovering = $0 }
        .onReceive(ticker) { now = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(subtitle), \(timeString) remaining")
    }

    /// Elapsed fraction of the current phase, 0 to 1. The ring fills as time passes.
    private var progress: Double {
        let duration = engine.currentPhaseDuration
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - engine.remaining(at: now) / duration))
    }

    private var timeString: String {
        let remaining = Int(engine.remaining(at: now).rounded(.up))
        return String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }

    private var subtitle: String {
        if isPaused { return "Paused" }
        switch engine.phase {
        case .focus: return "Focus · \(engine.round) of \(engine.roundsPerSet)"
        case .shortBreak, .longBreak: return engine.phase.displayName
        }
    }
}

/// 40 pt ring: 3.5 pt track at 12 % primary, accent progress with round caps starting at 12 o'clock.
/// Break uses a softer accent; paused uses grey with pause bars in the centre.
private struct PinProgressRing: View {
    let progress: Double
    let state: TimerState
    let isBreak: Bool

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
        case .idle, .running: isBreak ? Color.accentColor.opacity(0.45) : Color.accentColor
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
/// when Increase Contrast is on.
private struct PinSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var cornerRadius: CGFloat {
        if #available(macOS 26, *) { 22 } else { 16 }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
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
        if reduceTransparency {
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
