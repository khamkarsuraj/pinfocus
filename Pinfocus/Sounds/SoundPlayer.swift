import AVFoundation
import Combine
import Foundation
import OSLog

/// Where sound actually comes out. `AVAudioPlayerOutput` is the real one; tests record the calls.
@MainActor
protocol SoundOutput: AnyObject {
    /// Loads and prepares every sound so the first play has no latency.
    func preload(_ sounds: [BundledSound])
    /// Plays `sound` from the start at `volume` (0–1), cutting off a previous play of the same sound.
    func play(_ sound: BundledSound, volume: Double)
}

/// Plays the chosen sound when a phase ends (FR-21 to FR-23) and, when enabled, a soft tick once a second
/// through the last 10 seconds of a phase (#43).
///
/// Subscribes to `TimerEngine.phaseDidEnd`, which the engine sends exactly once per phase that runs out
/// (never on skip or reset, and once even when a sleep/wake catch-up tick lands long after the end), so
/// nothing here needs to de-duplicate. The tick follows `TimerEngine.didTick`, which only fires while the
/// engine is running and never on the tick that ends the phase, so pause, skip, reset and the completion
/// sound all silence it by themselves. Volume is the app's own (`SettingsStore.volume`), applied per play,
/// so it is independent of the system volume; `muted` suppresses phase-end sounds and ticks but not
/// previews, so the Sounds tab can still audition a choice.
@MainActor
final class SoundPlayer: ObservableObject {
    /// Seconds before the end of a phase during which the tick plays.
    static let tickWindow: TimeInterval = 10

    private let engine: TimerEngine
    private let settings: SettingsStore
    private let output: any SoundOutput
    private var cancellables = Set<AnyCancellable>()

    init(engine: TimerEngine, settings: SettingsStore, output: any SoundOutput = AVAudioPlayerOutput()) {
        self.engine = engine
        self.settings = settings
        self.output = output
    }

    /// Preloads every bundled sound and starts listening to the engine.
    func start() {
        output.preload(BundledSound.allCases)
        engine.phaseDidEnd
            .sink { [weak self] transition in self?.phaseDidEnd(transition) }
            .store(in: &cancellables)
        engine.didTick
            .sink { [weak self] remaining in self?.didTick(remaining: remaining) }
            .store(in: &cancellables)
    }

    func stop() {
        cancellables.removeAll()
    }

    /// Which setting applies to a phase that just ended: focus end or break end.
    static func choice(for endedPhase: TimerPhase, settings: SettingsStore) -> SoundChoice {
        endedPhase.isBreak ? settings.breakEndSound : settings.focusEndSound
    }

    /// Settings › Sounds "Preview": plays `choice` at the current volume, even while muted.
    func preview(_ choice: SoundChoice) {
        guard let sound = choice.bundledSound else { return }
        output.play(sound, volume: settings.volume)
    }

    private func didTick(remaining: TimeInterval) {
        guard settings.tickLast10Seconds, !settings.muted, remaining <= Self.tickWindow else { return }
        output.play(.tick, volume: settings.volume)
    }

    private func phaseDidEnd(_ transition: TimerEngine.PhaseTransition) {
        guard !settings.muted, let sound = Self.choice(for: transition.previous, settings: settings).bundledSound
        else { return }
        output.play(sound, volume: settings.volume)
    }
}

/// One `AVAudioPlayer` per bundled sound, prepared at launch (#21). No audio session exists on macOS, so
/// playback never ducks or interrupts other audio, and it works in accessory mode and over full-screen apps.
@MainActor
final class AVAudioPlayerOutput: SoundOutput {
    private let logger = Logger(subsystem: "app.pinfocus.mac", category: "Sounds")
    private(set) var players: [BundledSound: AVAudioPlayer] = [:]

    func preload(_ sounds: [BundledSound]) {
        for sound in sounds where players[sound] == nil {
            guard let url = sound.url, let player = try? AVAudioPlayer(contentsOf: url) else {
                logger.error("Missing bundled sound \(sound.fileName, privacy: .public)")
                continue
            }
            player.prepareToPlay()
            players[sound] = player
        }
    }

    func play(_ sound: BundledSound, volume: Double) {
        guard let player = players[sound] else { return }
        player.volume = Float(min(max(volume, 0), 1))
        player.currentTime = 0
        player.play()
    }
}
