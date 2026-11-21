import Foundation
import PinfocusCore
import Testing
@testable import Pinfocus

/// Records what would have been played.
@MainActor
private final class RecordingOutput: SoundOutput {
    var preloaded: [BundledSound] = []
    var plays: [(sound: BundledSound, volume: Double)] = []

    func preload(_ sounds: [BundledSound]) {
        preloaded = sounds
    }

    func play(_ sound: BundledSound, volume: Double) {
        plays.append((sound, volume))
    }
}

/// Keeps the player alive for the test: it only listens while it exists.
@MainActor
private final class Harness {
    let clock = ManualClock()
    let ticks = ManualTickSource()
    let output = RecordingOutput()
    let settings: SettingsStore
    let engine: TimerEngine
    let player: SoundPlayer

    init(_ configure: (SettingsStore) -> Void = { _ in }) {
        let suite = "app.pinfocus.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = SettingsStore(userDefaults: defaults)
        configure(settings)
        engine = TimerEngine(configuration: settings.timerConfiguration, clock: clock, tickSource: ticks)
        player = SoundPlayer(engine: engine, settings: settings, output: output)
        player.start()
    }

    /// Runs the current phase out: advances the clock past its end and ticks once.
    func runOut(extra: TimeInterval = 1) {
        clock.advance(by: engine.currentPhaseDuration + extra)
        ticks.tick()
    }
}

@MainActor
struct SoundPlayerTests {

    @Test func preloadsEveryBundledSoundOnStart() {
        let harness = Harness()
        #expect(harness.output.preloaded == BundledSound.allCases)
    }

    @Test func focusEndPlaysTheFocusSoundAtTheAppVolume() {
        let harness = Harness { settings in
            settings.focusEndSound = .singingBowl
            settings.volume = 0.3
        }
        harness.engine.start()
        harness.runOut()
        #expect(harness.output.plays.count == 1)
        #expect(harness.output.plays.first?.sound == .singingBowl)
        #expect(harness.output.plays.first?.volume == 0.3)
    }

    @Test func breakEndPlaysTheBreakSound() {
        let harness = Harness { settings in
            settings.breakEndSound = .chime
            settings.roundsPerSet = 1
        }
        let engine = harness.engine
        engine.skip() // idle, in the short break
        engine.start()
        harness.runOut()
        #expect(harness.output.plays.map(\.sound) == [.chime])

        // With one round per set the next break is long; it uses the same setting.
        engine.start() // focus
        harness.runOut()
        #expect(engine.phase == .longBreak)
        engine.start()
        harness.runOut()
        #expect(harness.output.plays.map(\.sound) == [.chime, .bell, .chime])
    }

    @Test func playsExactlyOnceAfterASleepWakeCatchUp() {
        let harness = Harness()
        harness.engine.start()
        // The Mac slept through the whole focus phase and most of an hour; the first tick after waking
        // lands long after the end, then ticks keep coming.
        harness.runOut(extra: 55 * 60)
        harness.ticks.tick()
        harness.ticks.tick()
        #expect(harness.output.plays.count == 1)
    }

    @Test func skipAndResetMakeNoSound() {
        let harness = Harness()
        let engine = harness.engine
        engine.start()
        engine.skip()
        engine.reset()
        engine.start()
        engine.skip()
        #expect(harness.output.plays.isEmpty)
    }

    @Test func mutedSuppressesPhaseEndSounds() {
        let harness = Harness { $0.muted = true }
        harness.engine.start()
        harness.runOut()
        #expect(harness.output.plays.isEmpty)
    }

    @Test func noneMeansSilence() {
        let harness = Harness { $0.focusEndSound = .none }
        harness.engine.start()
        harness.runOut()
        #expect(harness.output.plays.isEmpty)
    }

    @Test func previewPlaysTheChoiceAtTheCurrentVolumeEvenWhenMuted() {
        let harness = Harness { settings in
            settings.muted = true
            settings.volume = 0.5
        }
        harness.player.preview(.bell)
        harness.player.preview(.none)
        #expect(harness.output.plays.count == 1)
        #expect(harness.output.plays.first?.sound == .bell)
        #expect(harness.output.plays.first?.volume == 0.5)
    }

    @Test func autoStartStillPlaysEachPhaseEnd() {
        let harness = Harness { $0.autoStartNextPhase = true }
        harness.engine.start()
        harness.runOut() // focus → short break, running
        #expect(harness.engine.state == .running)
        harness.runOut() // short break → focus
        #expect(harness.output.plays.map(\.sound) == [.bell, .chime])
    }

    @Test func stopUnsubscribes() {
        let harness = Harness()
        harness.player.stop()
        harness.engine.start()
        harness.runOut()
        #expect(harness.output.plays.isEmpty)
    }

    @Test func tickPlaysExactlyTenTimesAtTheEndOfAPhaseWhenEnabled() {
        let harness = Harness { settings in
            settings.tickEnabled = true
            settings.volume = 0.4
        }
        harness.engine.start()
        // Once a second for the whole focus phase: ticks arrive at 29:59, 29:58, … 0:01, then the ending tick.
        for _ in 0..<(30 * 60) {
            harness.clock.advance(by: 1)
            harness.ticks.tick()
        }
        #expect(harness.engine.phase == .shortBreak)
        let ticks = harness.output.plays.filter { $0.sound == .tick }
        #expect(ticks.count == 10)
        #expect(ticks.allSatisfy { $0.volume == 0.4 })
        // The completion sound comes after the last tick, and nothing follows it.
        #expect(harness.output.plays.last?.sound == .bell)
        #expect(harness.output.plays.count == 11)
    }

    @Test func tickCanCoverJustTheLastFiveSeconds() {
        let harness = Harness { settings in
            settings.tickEnabled = true
            settings.tickSeconds = .five
        }
        harness.engine.start()
        for _ in 0..<(30 * 60) {
            harness.clock.advance(by: 1)
            harness.ticks.tick()
        }
        #expect(harness.output.plays.map(\.sound) == [.tick, .tick, .tick, .tick, .tick, .bell])

        // Switched to ten during a break, the next phase ticks for ten.
        harness.settings.tickSeconds = .ten
        harness.engine.start()
        harness.clock.advance(by: 5 * 60 - 10)
        harness.ticks.tick()
        #expect(harness.output.plays.last?.sound == .tick)
        #expect(harness.output.plays.count == 7)
    }

    @Test func tickIsOffByDefaultAndSilencedByMute() {
        let quiet = Harness()
        quiet.engine.start()
        quiet.clock.advance(by: 30 * 60 - 5)
        quiet.ticks.tick()
        #expect(quiet.output.plays.isEmpty)

        let muted = Harness { settings in
            settings.tickEnabled = true
            settings.muted = true
        }
        muted.engine.start()
        muted.clock.advance(by: 30 * 60 - 5)
        muted.ticks.tick()
        #expect(muted.output.plays.isEmpty)
    }

    @Test func tickStopsOnPauseAndPlaysNothingBeforeTheLastTenSeconds() {
        let harness = Harness { $0.tickEnabled = true }
        harness.engine.start()
        harness.clock.advance(by: 30 * 60 - 11)
        harness.ticks.tick() // 11 s left: too early
        #expect(harness.output.plays.isEmpty)
        harness.clock.advance(by: 1)
        harness.ticks.tick() // 10 s left: the first tick
        #expect(harness.output.plays.map(\.sound) == [.tick])

        harness.engine.pause()
        harness.clock.advance(by: 1)
        harness.ticks.tick() // the tick source is stopped while paused; a stray tick is ignored
        #expect(harness.output.plays.count == 1)
    }

    @Test func choiceDependsOnThePhaseThatEnded() {
        let harness = Harness { settings in
            settings.focusEndSound = .bell
            settings.breakEndSound = .singingBowl
        }
        #expect(SoundPlayer.choice(for: .focus, settings: harness.settings) == .bell)
        #expect(SoundPlayer.choice(for: .shortBreak, settings: harness.settings) == .singingBowl)
        #expect(SoundPlayer.choice(for: .longBreak, settings: harness.settings) == .singingBowl)
    }
}
