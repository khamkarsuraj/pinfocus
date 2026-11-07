#!/usr/bin/env python3
"""Synthesises the three bundled Pinfocus sounds (bell, chime, singing bowl) from scratch.

Additive synthesis only: a handful of decaying sine partials per sound, no samples and no
third-party audio, so the result is recorded in-house and needs no licence (see
Pinfocus/Resources/Sounds/LICENSES.md). Design principle 4: soft and short, no alarms.

Output: 44.1 kHz mono WAV files peak-normalised to -3 dBFS, then AAC in `.m4a` via afconvert.

    python3 -I Tools/generate_sounds.py Pinfocus/Resources/Sounds

Requires numpy and afconvert (ships with macOS).
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np

RATE = 44_100
PEAK = 10 ** (-3 / 20)  # -3 dBFS


def partials(seconds, spec, strike=0.004):
    """Sum of decaying sines. spec: (frequency Hz, amplitude, decay time constant s, detune Hz)."""
    t = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros_like(t)
    for freq, amp, tau, detune in spec:
        env = np.exp(-t / tau)
        tone = np.sin(2 * math.pi * freq * t)
        if detune:
            # Two neighbouring partials beat against each other: the slow "wobble" of a struck bowl.
            tone = 0.5 * (tone + np.sin(2 * math.pi * (freq + detune) * t))
        out += amp * env * tone
    # A very short attack so the onset is a soft tap, not a click.
    attack = np.minimum(1.0, t / strike)
    return out * attack


def finish(signal, fade_out=0.35):
    """Fade the tail to silence inside the file, then normalise the peak to -3 dBFS."""
    n = len(signal)
    fade = int(fade_out * RATE)
    window = np.ones(n)
    window[n - fade:] = np.linspace(1.0, 0.0, fade) ** 2
    signal = signal * window
    return signal / np.max(np.abs(signal)) * PEAK


def bell():
    """A small hand bell: bright but rounded, nothing above 1.3 kHz. 2.6 s."""
    f0 = 523.25  # C5
    return finish(partials(2.6, [
        (f0 * 0.5, 0.30, 1.40, 0),   # hum
        (f0, 1.00, 1.10, 0),         # prime
        (f0 * 1.19, 0.45, 0.80, 0),  # tierce (minor third, the bell colour)
        (f0 * 1.50, 0.30, 0.60, 0),  # quint
        (f0 * 2.00, 0.25, 0.45, 0),  # nominal
        (f0 * 2.51, 0.08, 0.25, 0),  # faint upper partial, dies in a quarter second
    ]))


def chime():
    """Two soft tube-chime notes, E5 then G5, a sixth of a second apart. 2.4 s."""
    def tube(f0):
        return partials(2.4, [
            (f0, 1.00, 0.90, 0),
            (f0 * 2.76, 0.22, 0.35, 0),  # first tube overtone
            (f0 * 5.40, 0.04, 0.12, 0),  # second overtone, a 120 ms sparkle only
        ])
    first = tube(659.25)   # E5
    second = tube(783.99)  # G5
    gap = int(0.17 * RATE)
    mix = first.copy()
    mix[gap:] += 0.85 * second[: len(second) - gap]
    return finish(mix)


def singing_bowl():
    """A struck singing bowl on A3 with a slow beat in the fundamental. 3.0 s."""
    f0 = 220.0
    return finish(partials(3.0, [
        (f0, 1.00, 1.60, 1.6),        # fundamental with a 1.6 Hz beat
        (f0 * 2.72, 0.40, 1.10, 2.2),  # bowl partials are stretched, not harmonic
        (f0 * 4.95, 0.16, 0.70, 0),
        (f0 * 7.65, 0.05, 0.40, 0),
    ], strike=0.012), fade_out=0.5)


def tick():
    """A soft wooden tick for the last 10 seconds (#43): 70 ms, two dull partials, normalised to
    -12 dBFS so it sits well under the phase-end sounds at the same volume setting."""
    signal = partials(0.07, [
        (880.0, 1.00, 0.012, 0),
        (440.0, 0.60, 0.020, 0),
    ], strike=0.002)
    quiet = 10 ** (-12 / 20)
    return finish(signal, fade_out=0.02) / PEAK * quiet


def write_wav(path, signal):
    data = np.clip(signal, -1.0, 1.0)
    pcm = (data * 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())


def report(name, signal):
    peak_db = 20 * math.log10(np.max(np.abs(signal)))
    spectrum = np.abs(np.fft.rfft(signal))
    freqs = np.fft.rfftfreq(len(signal), 1 / RATE)
    total = np.sum(spectrum ** 2)
    above_4k = np.sum(spectrum[freqs > 4000] ** 2)
    ratio_db = 10 * math.log10(above_4k / total) if above_4k > 0 else -math.inf
    print(f"{name:12s} {len(signal) / RATE:.2f} s  peak {peak_db:+.2f} dBFS  energy above 4 kHz {ratio_db:.0f} dB")


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out_dir, exist_ok=True)
    for name, make in (("bell", bell), ("chime", chime), ("singing-bowl", singing_bowl), ("tick", tick)):
        signal = make()
        report(name, signal)
        wav = os.path.join(out_dir, f"{name}.wav")
        m4a = os.path.join(out_dir, f"{name}.m4a")
        write_wav(wav, signal)
        subprocess.run(
            ["afconvert", "-f", "m4af", "-d", "aac", "-b", "128000", "-q", "127", "-s", "2", wav, m4a],
            check=True,
        )
        os.remove(wav)
        print(f"{'':12s} -> {m4a} ({os.path.getsize(m4a)} bytes)")


if __name__ == "__main__":
    main()
