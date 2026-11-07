# Bundled sounds

| File | Sound | Length | Origin |
| --- | --- | --- | --- |
| `bell.m4a` | Bell | 2.6 s | Recorded in-house (synthesised) |
| `chime.m4a` | Chime | 2.4 s | Recorded in-house (synthesised) |
| `singing-bowl.m4a` | Singing bowl | 3.0 s | Recorded in-house (synthesised) |
| `tick.m4a` | Tick (last 10 seconds) | 0.07 s | Recorded in-house (synthesised) |

All four were produced in-house for Pinfocus on 2026-11-06 by additive synthesis
(`Tools/generate_sounds.py` in the repository): a handful of decaying sine partials per sound,
no recordings, samples or third-party material of any kind. They are original works owned by the
Pinfocus author and are covered by the project's MIT licence (see `LICENSE` at the repository root),
which permits commercial redistribution inside the App Store build.

Format: AAC in `.m4a`, 44.1 kHz, mono, peak-normalised to −3 dBFS (the tick to −12 dBFS, so it stays
well under the phase-end sounds at the same volume setting), nothing above 4 kHz (design principle 4:
soft and short, no alarms).
