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

/// Plays the chosen sound when a phase ends (FR-21 to FR-23).
///
/// Subscribes to `TimerEngine.phaseDidEnd`, which the engine sends exactly once per phase that runs out
/// (never on skip or reset, and once even when a sleep/wake catch-up tick lands long after the end), so
/// nothing here needs to de-duplicate. Volume is the app's own (`SettingsStore.volume`), applied per play,
/// so it is independent of the system volume; `muted` suppresses phase-end sounds but not previews, so the
/// Sounds tab can still audition a choice.
@MainActor
final class SoundPlayer: ObservableObject {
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
