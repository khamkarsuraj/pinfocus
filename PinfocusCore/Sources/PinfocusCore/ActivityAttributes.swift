#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity on the Lock Screen and in the Dynamic Island (#108). The countdown is drawn from
/// `endDate` by the system, so the activity ticks on its own; the app updates it only when the phase,
/// state or round changes.
@available(iOS 16.1, *)
public struct PinfocusActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var phase: TimerPhase
        public var state: TimerState
        public var round: Int
        public var roundsPerSet: Int
        public var phaseDuration: TimeInterval
        public var endDate: Date?
        public var pausedRemaining: TimeInterval?
        /// The Mac's ring colour, `#RRGGBB`.
        public var accentHex: String?

        public init(snapshot: TimerSnapshot) {
            phase = snapshot.phase
            state = snapshot.state
            round = snapshot.round
            roundsPerSet = snapshot.roundsPerSet
            phaseDuration = snapshot.phaseDuration
            endDate = snapshot.endDate
            pausedRemaining = snapshot.pausedRemaining
            accentHex = snapshot.accentHex
        }

        /// The range the system counts down through while running.
        public var countdown: ClosedRange<Date>? {
            guard state == .running, let endDate else { return nil }
            return min(endDate.addingTimeInterval(-phaseDuration), endDate)...endDate
        }

        /// What to show instead of a live countdown: the frozen time while paused, the full phase when idle.
        public var staticTime: String {
            switch state {
            case .paused: PinTimeFormatter.clock(pausedRemaining ?? 0)
            case .idle, .running: PinTimeFormatter.clock(phaseDuration)
            }
        }
    }

    /// The Mac the timer runs on.
    public var controllerName: String

    public init(controllerName: String) {
        self.controllerName = controllerName
    }
}
#endif
