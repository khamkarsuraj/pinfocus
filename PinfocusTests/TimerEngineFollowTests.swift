import Combine
import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

/// Following a timer another Mac controls (#106).
@MainActor
struct TimerEngineFollowTests {
    private let clock = ManualClock()
    private let ticks = ManualTickSource()

    private func makeEngine(_ configuration: TimerConfiguration = .default) -> TimerEngine {
        TimerEngine(configuration: configuration, clock: clock, tickSource: ticks)
    }

    private func snapshot(
        state: TimerState,
        phase: TimerPhase = .shortBreak,
        duration: TimeInterval = 10 * 60,
        round: Int = 3,
        roundsPerSet: Int = 6,
        name: String = "Studio Mac"
    ) -> TimerSnapshot {
        TimerSnapshot(
            phase: phase,
            state: state,
            round: round,
            roundsPerSet: roundsPerSet,
            phaseDuration: duration,
            endDate: state == .running ? clock.now().addingTimeInterval(duration - 60) : nil,
            pausedRemaining: state == .paused ? 123 : nil,
            controllerID: "other",
            controllerName: name,
            updatedAt: clock.now(),
            targetDeviceIDs: ["me"],
            reminderFrequency: .once
        )
    }

    @Test func followingARunningTimerMirrorsItAndTicks() {
        let engine = makeEngine()
        engine.follow(snapshot(state: .running))

        #expect(engine.isFollowing)
        #expect(engine.remoteController == "Studio Mac")
        #expect(engine.phase == .shortBreak)
        #expect(engine.state == .running)
        #expect(engine.round == 3)
        #expect(engine.roundsPerSet == 6, "The controller's round structure, not this Mac's")
        #expect(engine.currentPhaseDuration == 10 * 60, "The controller's phase length, for the ring")
        #expect(engine.remaining(at: clock.now()) == 9 * 60)
        #expect(ticks.isRunning)

        clock.advance(by: 60)
        ticks.tick()
        #expect(engine.remaining(at: engine.tickDate) == 8 * 60)
    }

    @Test func followingAPausedTimerFreezesTheRemainingTime() {
        let engine = makeEngine()
        engine.start()
        engine.follow(snapshot(state: .paused))
        #expect(engine.state == .paused)
        #expect(!ticks.isRunning)
        clock.advance(by: 500)
        #expect(engine.remaining(at: clock.now()) == 123)
    }

    @Test func followingAnIdleTimerSettlesInItsPhase() {
        let engine = makeEngine()
        engine.start()
        engine.follow(snapshot(state: .idle, phase: .longBreak, duration: 20 * 60))
        #expect(engine.state == .idle)
        #expect(engine.phase == .longBreak)
        #expect(engine.remaining(at: clock.now()) == 20 * 60, "Idle shows the controller's full phase")
        #expect(!ticks.isRunning)
    }

    @Test func anyControlTakesTheTimerBack() {
        for control in [TimerEngine.pause, TimerEngine.skip, TimerEngine.restart, TimerEngine.reset, TimerEngine.toggle] {
            let engine = makeEngine()
            engine.follow(snapshot(state: .running))
            control(engine)()
            #expect(!engine.isFollowing)
            #expect(engine.remoteController == nil)
        }
    }

    @Test func aPauseKeepsTheFollowedPhaseLengthUntilTheNextPhaseBegins() {
        let engine = makeEngine()
        engine.follow(snapshot(state: .running))
        engine.pause()
        #expect(engine.currentPhaseDuration == 10 * 60, "The ring does not jump on taking over")
        #expect(engine.roundsPerSet == 4, "The round structure is this Mac's again")
        engine.resume()
        #expect(engine.currentPhaseDuration == 5 * 60, "A new phase uses this Mac's own length")
    }

    @Test func aFollowedPhaseRunningOutWaitsForTheController() {
        let engine = makeEngine(TimerConfiguration(
            focusDuration: 25 * 60, shortBreakDuration: 5 * 60, longBreakDuration: 15 * 60, roundsPerSet: 4, autoStartNextPhase: true
        ))
        var transitions: [TimerEngine.PhaseTransition] = []
        let cancellable = engine.phaseDidEnd.sink { transitions.append($0) }
        defer { cancellable.cancel() }

        engine.follow(snapshot(state: .running, phase: .focus, round: 2, roundsPerSet: 2))
        clock.advance(by: 10 * 60)
        ticks.tick()
        #expect(transitions.count == 1, "The sound still plays here")
        #expect(engine.state == .idle, "Auto-start is the controller's call")
        #expect(engine.phase == .longBreak, "Round 2 of 2 ends in the long break")
        #expect(engine.isFollowing)
    }

    @Test func stopFollowingKeepsWhatIsOnScreen() {
        let engine = makeEngine()
        engine.follow(snapshot(state: .running))
        engine.stopFollowing()
        #expect(!engine.isFollowing)
        #expect(engine.state == .running)
        #expect(engine.phase == .shortBreak)
        #expect(engine.remaining(at: clock.now()) == 9 * 60)
    }
}
