import Foundation

/// The three phases of a Pomodoro cycle.
enum TimerPhase: String, Codable, CaseIterable, Sendable {
    case focus
    case shortBreak
    case longBreak

    var isBreak: Bool { self != .focus }

    var displayName: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
    }
}

/// Whether the engine is counting down, paused, or waiting to be started.
enum TimerState: String, Codable, Sendable {
    case idle
    case running
    case paused
}

/// Durations and round structure injected into `TimerEngine`.
/// Changing the configuration applies to the *next* phase; the running phase keeps its end date.
struct TimerConfiguration: Equatable, Sendable {
    var focusDuration: TimeInterval
    var shortBreakDuration: TimeInterval
    var longBreakDuration: TimeInterval
    var roundsPerSet: Int
    var autoStartNextPhase: Bool

    static let `default` = TimerConfiguration(
        focusDuration: 25 * 60,
        shortBreakDuration: 5 * 60,
        longBreakDuration: 15 * 60,
        roundsPerSet: 4,
        autoStartNextPhase: false
    )

    func duration(for phase: TimerPhase) -> TimeInterval {
        switch phase {
        case .focus: focusDuration
        case .shortBreak: shortBreakDuration
        case .longBreak: longBreakDuration
        }
    }
}
