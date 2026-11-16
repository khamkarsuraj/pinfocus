import Combine
import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

@MainActor
struct TimerEngineTests {
    private let clock = ManualClock()
    private let ticks = ManualTickSource()

    private func makeEngine(_ configuration: TimerConfiguration = .default) -> TimerEngine {
        TimerEngine(configuration: configuration, clock: clock, tickSource: ticks)
    }

    @Test func didTickReportsSecondsLeftAndSkipsTheEndingTick() {
        let engine = makeEngine(TimerConfiguration(
            focusDuration: 3, shortBreakDuration: 1, longBreakDuration: 1, roundsPerSet: 4, autoStartNextPhase: false
        ))
        var reported: [TimeInterval] = []
        let cancellable = engine.didTick.sink { reported.append($0) }
        defer { cancellable.cancel() }

        ticks.tick() // idle: nothing
        engine.start()
        for _ in 0..<3 {
            clock.advance(by: 1)
            ticks.tick()
        }
        #expect(engine.state == .idle)
        #expect(engine.phase == .shortBreak)
        #expect(reported == [2, 1])
    }

    @Test func idleEngineReportsFullFocusDuration() {
        let engine = makeEngine()
        #expect(engine.phase == .focus)
        #expect(engine.state == .idle)
        #expect(engine.round == 1)
        #expect(engine.endDate == nil)
        #expect(engine.remaining(at: clock.now()) == 25 * 60)
    }

    @Test func tickDateFollowsTheClockOnlyWhileRunning() {
        let engine = makeEngine()
        let launch = clock.now()
        #expect(engine.tickDate == launch)

        clock.advance(by: 5)
        engine.start()
        #expect(engine.tickDate == clock.now())

        clock.advance(by: 1)
        ticks.tick()
        #expect(engine.tickDate == clock.now())
        #expect(engine.remaining(at: engine.tickDate) == 25 * 60 - 1)

        engine.pause()
        let pausedAt = engine.tickDate
        clock.advance(by: 30)
        ticks.tick() // the tick source is stopped while paused; a stray tick changes nothing
        #expect(engine.tickDate == pausedAt)
        #expect(engine.remaining(at: engine.tickDate) == 25 * 60 - 1)
    }

    @Test func startSetsEndDateFromClock() {
        let engine = makeEngine()
        engine.start()
        #expect(engine.state == .running)
        #expect(engine.endDate == clock.now().addingTimeInterval(25 * 60))
        #expect(ticks.isRunning)
        clock.advance(by: 60)
        #expect(engine.remaining(at: clock.now()) == 24 * 60)
    }

    @Test func pauseAndResumePreserveRemainingWithinTenMilliseconds() {
        let engine = makeEngine()
        engine.start()
        clock.advance(by: 100.004)
        engine.pause()
        #expect(engine.state == .paused)
        #expect(engine.endDate == nil)
        #expect(ticks.isRunning == false)
        let atPause = engine.remaining(at: clock.now())
        #expect(abs(atPause - (25 * 60 - 100.004)) < 0.01)

        clock.advance(by: 3_600) // time passes while paused
        #expect(engine.remaining(at: clock.now()) == atPause)

        engine.resume()
        #expect(engine.state == .running)
        #expect(abs(engine.remaining(at: clock.now()) - atPause) < 0.01)
        #expect(ticks.isRunning)
    }

    @Test func toggleCyclesIdleRunningPaused() {
        let engine = makeEngine()
        engine.toggle()
        #expect(engine.state == .running)
        engine.toggle()
        #expect(engine.state == .paused)
        engine.toggle()
        #expect(engine.state == .running)
    }

    @Test func skipFromFocusGoesToShortBreakAndIncrementsRound() {
        let engine = makeEngine()
        engine.skip()
        #expect(engine.phase == .shortBreak)
        #expect(engine.round == 2)
        #expect(engine.state == .idle)
    }

    @Test func skipFromShortBreakReturnsToFocusWithoutChangingRound() {
        let engine = makeEngine()
        engine.skip()
        engine.skip()
        #expect(engine.phase == .focus)
        #expect(engine.round == 2)
    }

    @Test func skipFromLongBreakReturnsToFocusRoundOne() {
        let engine = makeEngine()
        for _ in 0..<7 { engine.skip() } // F1 SB F2 SB F3 SB F4 -> LB
        #expect(engine.phase == .longBreak)
        #expect(engine.round == 1)
        engine.skip()
        #expect(engine.phase == .focus)
        #expect(engine.round == 1)
    }

    @Test func longBreakAfterFourRoundsAndRoundWraps() {
        let engine = makeEngine()
        var phases: [TimerPhase] = []
        var rounds: [Int] = []
        for _ in 0..<8 {
            engine.skip()
            phases.append(engine.phase)
            rounds.append(engine.round)
        }
        #expect(phases == [.shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak, .focus])
        #expect(rounds == [2, 2, 3, 3, 4, 4, 1, 1])
    }

    @Test func nextPhaseNamesWhatEachSkipLandsOn() {
        let engine = makeEngine()
        for _ in 0..<8 {
            let expected = engine.nextPhase
            engine.skip()
            #expect(engine.phase == expected)
        }
        // Focus in the set's last round is followed by the long break.
        engine.reset()
        for _ in 0..<6 { engine.skip() }
        #expect(engine.phase == .focus)
        #expect(engine.round == 4)
        #expect(engine.nextPhase == .longBreak)
    }

    @Test func skipWhileRunningKeepsRunning() {
        let engine = makeEngine()
        engine.start()
        clock.advance(by: 30)
        engine.skip()
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .running)
        #expect(engine.remaining(at: clock.now()) == 5 * 60)
    }

    @Test func skipDoesNotEmitPhaseDidEnd() {
        let engine = makeEngine()
        var events = 0
        let cancellable = engine.phaseDidEnd.sink { _ in events += 1 }
        engine.start()
        engine.skip()
        #expect(events == 0)
        cancellable.cancel()
    }

    @Test func restartWhileRunningStartsThePhaseAgainInFull() {
        let engine = makeEngine()
        engine.skip()  // focus → short break, round 2
        engine.start()
        clock.advance(by: 90)
        engine.restart()
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .running)
        #expect(engine.round == 2)
        #expect(engine.remaining(at: clock.now()) == 5 * 60)
    }

    @Test func restartWhilePausedOrIdleLandsIdleAtTheFullLength() {
        let engine = makeEngine()
        engine.start()
        clock.advance(by: 30)
        engine.pause()
        engine.restart()
        #expect(engine.state == .idle)
        #expect(engine.phase == .focus)
        #expect(engine.round == 1)
        #expect(engine.remaining(at: clock.now()) == 25 * 60)

        engine.restart()  // idle again: nothing changes
        #expect(engine.state == .idle)
        #expect(engine.remaining(at: clock.now()) == 25 * 60)
    }

    @Test func restartDoesNotEmitPhaseDidEnd() {
        let engine = makeEngine()
        var events = 0
        let cancellable = engine.phaseDidEnd.sink { _ in events += 1 }
        engine.start()
        engine.restart()
        engine.pause()
        engine.restart()
        #expect(events == 0)
        cancellable.cancel()
    }

    @Test func resetReturnsToIdleFocusRoundOne() {
        let engine = makeEngine()
        engine.skip()
        engine.skip()
        engine.start()
        engine.reset()
        #expect(engine.phase == .focus)
        #expect(engine.state == .idle)
        #expect(engine.round == 1)
        #expect(engine.endDate == nil)
        #expect(engine.pausedRemaining == nil)
        #expect(ticks.isRunning == false)
    }

    @Test func phaseEndsExactlyOnceWhenClockJumpsPastEndDate() {
        let engine = makeEngine()
        var transitions: [TimerEngine.PhaseTransition] = []
        let cancellable = engine.phaseDidEnd.sink { transitions.append($0) }

        engine.start()
        clock.advance(by: 3 * 60 * 60) // laptop slept for three hours
        ticks.tick()
        ticks.tick()
        ticks.tick()

        #expect(transitions == [.init(previous: .focus, next: .shortBreak)])
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .idle) // autoStartNextPhase is off
        #expect(engine.round == 2)
        cancellable.cancel()
    }

    @Test func tickBeforeEndDateDoesNothing() {
        let engine = makeEngine()
        engine.start()
        clock.advance(by: 25 * 60 - 1)
        ticks.tick()
        #expect(engine.state == .running)
        #expect(engine.phase == .focus)
        clock.advance(by: 1)
        ticks.tick()
        #expect(engine.phase == .shortBreak)
    }

    @Test func autoStartBeginsNextPhaseWhenEnabled() {
        var configuration = TimerConfiguration.default
        configuration.autoStartNextPhase = true
        let engine = makeEngine(configuration)
        engine.start()
        clock.advance(by: 25 * 60)
        ticks.tick()
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .running)
        #expect(engine.remaining(at: clock.now()) == 5 * 60)
    }

    @Test func changingDurationsAppliesToNextPhaseNotRunningOne() {
        let engine = makeEngine()
        engine.start()
        let originalEnd = engine.endDate
        engine.configuration.focusDuration = 50 * 60
        engine.configuration.shortBreakDuration = 10 * 60
        #expect(engine.endDate == originalEnd)
        #expect(engine.remaining(at: clock.now()) == 25 * 60)

        engine.skip()
        #expect(engine.remaining(at: clock.now()) == 10 * 60)
        engine.skip()
        #expect(engine.remaining(at: clock.now()) == 50 * 60)
    }

    @Test func remainingNeverGoesNegative() {
        let engine = makeEngine()
        engine.start()
        clock.advance(by: 60 * 60)
        #expect(engine.remaining(at: clock.now()) == 0)
    }

    @Test func lateTicksDoNotMoveTheEndDate() {
        let engine = makeEngine()
        let startedAt = clock.now()
        engine.start()
        // Ticks arriving late (1.2 s apart) must not shift the end date; the phase ends on the
        // first tick at or after it.
        var ticksUntilEnd = 0
        while engine.state == .running {
            clock.advance(by: 1.2)
            ticks.tick()
            ticksUntilEnd += 1
        }
        #expect(ticksUntilEnd == 1_250) // ceil(1500 / 1.2)
        #expect(engine.phase == .shortBreak)
        #expect(clock.now().timeIntervalSince(startedAt) >= 25 * 60)
        #expect(clock.now().timeIntervalSince(startedAt) < 25 * 60 + 1.2)
    }
}
