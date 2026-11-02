import Combine
import AppKit
import SwiftUI

/// Spike for issue #4: a bare non-activating floating panel, verified by hand over full-screen apps.
/// Launch the app with `--pin-spike` (enabled in the shared scheme) to show it.
/// Replaced by `PinWindowController` in M2; keep it until the spike table on #4 is filled in.
@MainActor
final class PinSpikeController {
    /// Candidate sizes from the PRD; the spike decides which to keep.
    static let compactSize = NSSize(width: 120, height: 48)
    static let regularSize = NSSize(width: 200, height: 72)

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

private struct PinSpikeView: View {
    @ObservedObject var engine: TimerEngine
    @State private var now = Date()
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pin.fill")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(timeString)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("\(engine.phase.displayName) · \(engine.round)/\(engine.roundsPerSet)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: engine.toggle) {
                Image(systemName: engine.state == .running ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(engine.state == .running ? "Pause" : "Start")
        }
        .padding(.horizontal, 14)
        .frame(width: PinSpikeController.regularSize.width, height: PinSpikeController.regularSize.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onReceive(ticker) { now = $0 }
    }

    private var timeString: String {
        let remaining = Int(engine.remaining(at: now).rounded(.up))
        return String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }
}
