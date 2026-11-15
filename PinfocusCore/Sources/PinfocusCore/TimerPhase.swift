import Foundation

/// The three phases of a Pomodoro cycle.
public enum TimerPhase: String, Codable, CaseIterable, Sendable {
    case focus
    case shortBreak
    case longBreak

    public var isBreak: Bool { self != .focus }

    public var displayName: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
    }
}

/// Whether the engine is counting down, paused, or waiting to be started.
public enum TimerState: String, Codable, Sendable {
    case idle
    case running
    case paused
}

/// Durations and round structure injected into `TimerEngine`.
/// Changing the configuration applies to the *next* phase; the running phase keeps its end date.
public struct TimerConfiguration: Equatable, Sendable {
    public var focusDuration: TimeInterval
    public var shortBreakDuration: TimeInterval
    public var longBreakDuration: TimeInterval
    public var roundsPerSet: Int
    public var autoStartNextPhase: Bool

    public init(
        focusDuration: TimeInterval,
        shortBreakDuration: TimeInterval,
        longBreakDuration: TimeInterval,
        roundsPerSet: Int,
        autoStartNextPhase: Bool
    ) {
        self.focusDuration = focusDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
        self.roundsPerSet = roundsPerSet
        self.autoStartNextPhase = autoStartNextPhase
    }

    public static let `default` = TimerConfiguration(
        focusDuration: 25 * 60,
        shortBreakDuration: 5 * 60,
        longBreakDuration: 15 * 60,
        roundsPerSet: 4,
        autoStartNextPhase: false
    )

    public func duration(for phase: TimerPhase) -> TimeInterval {
        switch phase {
        case .focus: focusDuration
        case .shortBreak: shortBreakDuration
        case .longBreak: longBreakDuration
        }
    }
}
