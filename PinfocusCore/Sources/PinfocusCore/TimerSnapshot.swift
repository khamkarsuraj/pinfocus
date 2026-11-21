import Foundation

/// The whole timer as one value, written to iCloud by the Mac that controls it and read by every other
/// device (#104). Remaining time is a function of `endDate`, as in `TimerEngine`, so a follower keeps
/// counting if the controller goes offline, and the phone's shield lifts on time without any push.
public struct TimerSnapshot: Codable, Equatable, Sendable {
    public var phase: TimerPhase
    public var state: TimerState
    /// 1-based focus round within the set.
    public var round: Int
    public var roundsPerSet: Int
    /// Full length of the current phase, for progress rings.
    public var phaseDuration: TimeInterval
    /// Set while running.
    public var endDate: Date?
    /// Set while paused.
    public var pausedRemaining: TimeInterval?
    /// The device that wrote this snapshot: the one controlling the timer.
    public var controllerID: String
    public var controllerName: String
    /// When the controller wrote it. The newest snapshot wins when two devices write at once.
    public var updatedAt: Date
    /// The devices the controller chose in Settings › Sync. Others ignore the snapshot.
    public var targetDeviceIDs: Set<String>
    public var reminderFrequency: ReminderFrequency
    /// The Mac's "Ring and control colour" as `#RRGGBB`, so every device draws the timer the same way.
    public var accentHex: String?

    public init(
        phase: TimerPhase,
        state: TimerState,
        round: Int,
        roundsPerSet: Int,
        phaseDuration: TimeInterval,
        endDate: Date?,
        pausedRemaining: TimeInterval?,
        controllerID: String,
        controllerName: String,
        updatedAt: Date,
        targetDeviceIDs: Set<String>,
        reminderFrequency: ReminderFrequency,
        accentHex: String? = nil
    ) {
        self.phase = phase
        self.state = state
        self.round = round
        self.roundsPerSet = roundsPerSet
        self.phaseDuration = phaseDuration
        self.endDate = endDate
        self.pausedRemaining = pausedRemaining
        self.controllerID = controllerID
        self.controllerName = controllerName
        self.updatedAt = updatedAt
        self.targetDeviceIDs = targetDeviceIDs
        self.reminderFrequency = reminderFrequency
        self.accentHex = accentHex
    }

    /// Seconds left in the phase at `now`. Never negative; the full phase while idle.
    public func remaining(at now: Date) -> TimeInterval {
        switch state {
        case .idle:
            return phaseDuration
        case .paused:
            return pausedRemaining ?? 0
        case .running:
            guard let endDate else { return 0 }
            return max(0, endDate.timeIntervalSince(now))
        }
    }

    /// Running or paused: something worth showing on another device.
    public var isActive: Bool { state != .idle }

    public func targets(_ deviceID: String) -> Bool {
        targetDeviceIDs.contains(deviceID)
    }

    /// The fields that matter to other devices. Two snapshots that agree here need no new write.
    public func describesSameTimer(as other: TimerSnapshot) -> Bool {
        phase == other.phase
            && state == other.state
            && round == other.round
            && roundsPerSet == other.roundsPerSet
            && phaseDuration == other.phaseDuration
            && endDate == other.endDate
            && pausedRemaining == other.pausedRemaining
            && controllerID == other.controllerID
            && targetDeviceIDs == other.targetDeviceIDs
            && reminderFrequency == other.reminderFrequency
            && accentHex == other.accentHex
    }
}
