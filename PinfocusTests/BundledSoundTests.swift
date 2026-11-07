import AVFoundation
import Testing
@testable import Pinfocus

/// Acceptance criteria of #20 (three phase-end sounds, each under 3 s, under 500 KB together) and #43
/// (a tick under 100 ms, quieter than the rest).
struct BundledSoundTests {
    @Test func everySoundIsInTheBundle() {
        for sound in BundledSound.allCases {
            #expect(sound.url != nil, "\(sound.fileName).m4a is missing from the app bundle")
        }
    }

    @Test func everySoundIsUnderThreeSecondsAndMonoAt44100() throws {
        for sound in BundledSound.allCases {
            let url = try #require(sound.url)
            let file = try AVAudioFile(forReading: url)
            let seconds = Double(file.length) / file.processingFormat.sampleRate
            if sound == .tick {
                #expect(seconds < 0.1, "the tick is \(seconds) s")
            } else {
                #expect(seconds > 1.5 && seconds <= 3.0, "\(sound.fileName) is \(seconds) s")
            }
            #expect(file.processingFormat.sampleRate == 44_100)
            #expect(file.processingFormat.channelCount == 1)
        }
    }

    @Test func phaseEndSoundsAreEverythingButTheTick() {
        #expect(BundledSound.phaseEndSounds == [.bell, .chime, .singingBowl])
        #expect(Set(BundledSound.allCases) == Set(BundledSound.phaseEndSounds + [.tick]))
    }

    @Test func allThreeTotalUnder500KB() throws {
        var total = 0
        for sound in BundledSound.allCases {
            let url = try #require(sound.url)
            let size = try #require(FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
            total += size
        }
        #expect(total < 500_000)
    }

    @Test func peakIsAboutMinus3dBFS() throws {
        for sound in BundledSound.allCases {
            let url = try #require(sound.url)
            let file = try AVAudioFile(forReading: url)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
            try file.read(into: buffer)
            let samples = try #require(buffer.floatChannelData?[0])
            var peak: Float = 0
            for index in 0..<Int(buffer.frameLength) {
                peak = max(peak, abs(samples[index]))
            }
            let dBFS = 20 * log10(peak)
            // AAC rounds the peak a little either way; the target is -3 dBFS with no clipping,
            // and -12 dBFS for the tick so it sits under the phase-end sounds.
            if sound == .tick {
                #expect(dBFS > -14 && dBFS < -10, "the tick peaks at \(dBFS) dBFS")
            } else {
                #expect(dBFS > -4.5 && dBFS < -1.5, "\(sound.fileName) peaks at \(dBFS) dBFS")
            }
        }
    }

    @MainActor
    @Test func realOutputPreparesAPlayerPerSoundAndPlaysSilentlyAtZeroVolume() {
        let output = AVAudioPlayerOutput()
        output.preload(BundledSound.allCases)
        #expect(output.players.count == BundledSound.allCases.count)
        output.play(.bell, volume: 0)
        #expect(output.players[.bell]?.volume == 0)
        #expect(output.players[.bell]?.isPlaying == true)
        output.players[.bell]?.stop()
    }

    @Test func choicesMapToFiles() {
        #expect(SoundChoice.bell.bundledSound == .bell)
        #expect(SoundChoice.chime.bundledSound == .chime)
        #expect(SoundChoice.singingBowl.bundledSound == .singingBowl)
        #expect(SoundChoice.none.bundledSound == nil)
        #expect(SoundChoice.none.displayName == "None")
        #expect(SoundChoice.singingBowl.displayName == "Singing bowl")
    }
}
