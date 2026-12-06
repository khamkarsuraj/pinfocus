import Combine
import Foundation
import PinfocusCore

/// Single source of truth for the Pomodoro timer. No UI.
///
/// Remaining time is a pure function of `endDate` (running) or `pausedRemaining` (paused),
/// never of counted ticks, so sleep/wake and clock changes need no correction (FR-3).
/// Every surface (pins, chip, popover) observes this one object (design principle 2).
@MainActor
final class TimerEngine: ObservableObject {
    /// Emitted once when a phase ends by running out (not on `skip()` or `reset()`).
    /// `SoundPlayer` subscribes to this later.
    struct PhaseTransition: Equatable, Sendable {
        let previous: TimerPhase
        let next: TimerPhase
    }

    @Published private(set) var phase: TimerPhase = .focus
    @Published private(set) var state: TimerState = .idle
    /// 1-based index of the current focus round within the set.
    @Published private(set) var round: Int = 1
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval?
    /// The clock reading at the last tick or control. Views render `remaining(at: tickDate)` so they
    /// redraw once per second while running and not at all while paused or idle (NFR CPU).
    @Published private(set) var tickDate: Date

    /// Applies to the next phase; the running phase keeps its end date.
    var configuration: TimerConfiguration

    var roundsPerSet: Int { configuration.roundsPerSet }

    let phaseDidEnd = PassthroughSubject<PhaseTransition, Never>()

    /// Emitted on every tick that does not end the phase, with the seconds still to run. Drives the
    /// last-10-seconds tick sound (#43); nothing is sent while paused or idle, or on the ending tick.
    let didTick = PassthroughSubject<TimeInterval, Never>()

    private let clock: any TimerClock
    private let tickSource: any TickSource

    init(
        configuration: TimerConfiguration = .default,
        clock: any TimerClock = SystemClock(),
        tickSource: any TickSource = DispatchTickSource()
    ) {
        self.configuration = configuration
        self.clock = clock
        self.tickSource = tickSource
        tickDate = clock.now()
    }

    // MARK: - Reading time

    /// Seconds left in the current phase at `now`. Never negative.
    func remaining(at now: Date) -> TimeInterval {
        switch state {
        case .idle:
            return configuration.duration(for: phase)
        case .paused:
            return pausedRemaining ?? 0
        case .running:
            guard let endDate else { return 0 }
            return max(0, endDate.timeIntervalSince(now))
        }
    }

    /// Convenience using the injected clock.
    func remaining() -> TimeInterval {
        remaining(at: clock.now())
    }

    /// Full length of the current phase, for progress rings.
    var currentPhaseDuration: TimeInterval {
        configuration.duration(for: phase)
    }

    /// The phase that follows the current one: a break after focus, long once the set's last round is
    /// done, and focus after either break.
    var nextPhase: TimerPhase {
        switch phase {
        case .focus: round >= configuration.roundsPerSet ? .longBreak : .shortBreak
        case .shortBreak, .longBreak: .focus
        }
    }

    // MARK: - Controls (FR-2)

    /// Starts the current phase from its full duration, or resumes if paused.
    func start() {
        switch state {
        case .running:
            return
        case .paused:
            resume()
        case .idle:
            beginPhase(phase, duration: configuration.duration(for: phase))
        }
    }

    func pause() {
        guard state == .running, let endDate else { return }
        tickDate = clock.now()
        pausedRemaining = max(0, endDate.timeIntervalSince(tickDate))
        self.endDate = nil
        state = .paused
        tickSource.stop()
    }

    func resume() {
        guard state == .paused, let pausedRemaining else { return }
        beginPhase(phase, duration: pausedRemaining)
    }

    /// Start when idle, resume when paused, pause when running.
    func toggle() {
        switch state {
        case .running: pause()
        case .paused: resume()
        case .idle: start()
        }
    }

    /// Advances to the next phase without emitting `phaseDidEnd`.
    /// A running timer keeps running into the next phase; a paused or idle one lands idle.
    func skip() {
        let wasRunning = state == .running
        let next = advancePhase()
        if wasRunning {
            beginPhase(next, duration: configuration.duration(for: next))
        } else {
            settleIdle(in: next)
        }
    }

    /// The current phase again from its full length, for a focus block that was interrupted. A running
    /// phase keeps running; a paused or idle one lands idle at the full length. The round stays, and
    /// `phaseDidEnd` is not emitted.
    func restart() {
        let duration = configuration.duration(for: phase)
        if state == .running {
            beginPhase(phase, duration: duration)
        } else {
            settleIdle(in: phase)
        }
    }

    /// Back to focus, round 1, idle.
    func reset() {
        tickSource.stop()
        phase = .focus
        round = 1
        settleIdle(in: .focus)
    }

    // MARK: - Ticking

    /// Called once per second while running. Ends the phase exactly once when `now >= endDate`.
    func tick() {
        guard state == .running, let endDate else { return }
        tickDate = clock.now()
        if tickDate >= endDate {
            completePhase()
        } else {
            didTick.send(endDate.timeIntervalSince(tickDate))
        }
    }

    // MARK: - Private

    private func beginPhase(_ newPhase: TimerPhase, duration: TimeInterval) {
        phase = newPhase
        tickDate = clock.now()
        endDate = tickDate.addingTimeInterval(duration)
        pausedRemaining = nil
        state = .running
        tickSource.start { [weak self] in self?.tick() }
    }

    private func settleIdle(in newPhase: TimerPhase) {
        tickSource.stop()
        tickDate = clock.now()
        phase = newPhase
        endDate = nil
        pausedRemaining = nil
        state = .idle
    }

    private func completePhase() {
        let previous = phase
        let next = advancePhase()
        if configuration.autoStartNextPhase {
            beginPhase(next, duration: configuration.duration(for: next))
        } else {
            settleIdle(in: next)
        }
        phaseDidEnd.send(PhaseTransition(previous: previous, next: next))
    }

    /// Returns `nextPhase` and updates `round`. Leaving focus increments the round; after `roundsPerSet`
    /// rounds the break is long and the counter wraps to 1.
    private func advancePhase() -> TimerPhase {
        let next = nextPhase
        switch next {
        case .shortBreak: round += 1
        case .longBreak: round = 1
        case .focus: break
        }
        return next
    }
}
