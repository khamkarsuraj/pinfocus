# Pinfocus

[![CI](https://github.com/khamkarsuraj/pinfocus/actions/workflows/ci.yml/badge.svg)](https://github.com/khamkarsuraj/pinfocus/actions/workflows/ci.yml)

A Pomodoro timer for macOS that lives in a small floating pin and a menu bar chip, visible over
full-screen apps, and never steals focus.

## Requirements

- macOS 13 Ventura or later to run (Universal: Apple silicon and Intel)
- Xcode 26 or later to build (Swift 6, Swift Testing)
- [SwiftLint](https://github.com/realm/SwiftLint) (optional locally, required in CI): `brew install swiftlint`

## Build and run

Open `Pinfocus.xcodeproj` and run the `Pinfocus` scheme, or from the terminal:

```sh
xcodebuild -project Pinfocus.xcodeproj -scheme Pinfocus -destination 'platform=macOS' build
```

On launch the app shows a chip in the menu bar and a floating pin on every display. With “All
displays” off there is one pin, on the menu bar display until you drag it to another one. Click the chip for the popover; right-click it for a
minimal menu. “Menu bar only” in Settings › General hides the pins and the Dock icon. There is no
main window; pins and the menu bar chip are the UI. Settings has General, Timer, Pins, Appearance,
Sounds and About tabs; every change applies live.

### Direct-download build

`PinfocusDirect.xcodeproj` builds the same sources as the copy distributed outside the Mac App Store.
It differs in three ways, all kept out of `Pinfocus.xcodeproj`:

- the `DIRECT_DISTRIBUTION` compilation condition, which compiles in `UpdateController`, the
  “Check for Updates…” item in the chip's menu, and the “Check automatically” toggle in Settings ›
  About (in the App Store build, “Check for Updates…” there opens the App Store's Updates page)
- [Sparkle](https://sparkle-project.org) as a Swift package, checking the appcast once a day
  (`Direct/Info.plist`)
- `Direct/PinfocusDirect.entitlements`: the sandbox plus outbound network access for those checks

```sh
xcodebuild -project PinfocusDirect.xcodeproj -scheme PinfocusDirect -destination 'platform=macOS' build
```

`SPARKLE_PUBLIC_ED_KEY` in the project is the public half of the Pinfocus signing key (generated
with Sparkle's `generate_keys`, account `ed25519`; the private half lives only in the developer's
keychain and the `SPARKLE_PRIVATE_ED_KEY` repository secret). The appcast is expected at
`https://khamkarsuraj.github.io/pinfocus/appcast.xml` (`SPARKLE_FEED_URL`).

## Tests

```sh
xcodebuild -project Pinfocus.xcodeproj -scheme Pinfocus -destination 'platform=macOS' test
```

Tests use Swift Testing and live in `PinfocusTests`. The timer tests drive a `ManualClock` and a
`ManualTickSource`, so sleep/wake and clock jumps are simulated without waiting.

## Layout

| Folder | Owns |
| --- | --- |
| `Pinfocus/App` | `PinfocusApp` (SwiftUI lifecycle) and `AppDelegate` (owns every controller) |
| `Pinfocus/Timer` | `TimerEngine`, the single source of truth, plus its clock and tick source |
| `Pinfocus/Settings` | `SettingsStore`, `UserDefaults`-backed with registered defaults, and the Settings window |
| `Pinfocus/Pins` | Floating pin panels, one per display, with the right-click menu |
| `Pinfocus/MenuBar` | Status item chip (a template image, so it matches the menu bar), the popover and the fallback menu |
| `Pinfocus/Pointer` | The countdown bubble that follows the pointer through the last 5 or 10 seconds of a phase |
| `Pinfocus/Sounds` | `SoundPlayer` (plays the chosen sound when a phase ends) and the `BundledSound` list |
| `Pinfocus/Onboarding` | First-launch flow (M5) |
| `Pinfocus/Resources` | Asset catalog and the bundled sounds (`Sounds/`, with `LICENSES.md`) |
| `Tools` | `generate_sounds.py` (bundled sounds), `generate_app_icon.swift`, `measure_performance.sh` and `measure_timer_accuracy.py` (the numbers below), `appstore_screenshots.sh` (App Store screenshots from the real views) |
| `AppStore` | Listing copy, review notes and the privacy answers for App Store Connect; `screenshots/` is generated and not committed |
| `site` | The landing page and privacy policy, deployed to GitHub Pages by `pages.yml` |

## Performance

Targets from the PRD, measured on a Release build with `Tools/measure_performance.sh` (CPU, memory,
size, launch) and `Tools/measure_timer_accuracy.py` (drift). Numbers from 2026-11-07, build at the
M6 merge:

| Target | Measured | Machine |
| --- | --- | --- |
| CPU under 1 % average with a pin visible and the timer running | **1.3 %** over 5 min (0.0 % while paused or idle); see #63 | Apple M3 Pro, macOS 26.6.2 |
| Memory under 60 MB with pins on 3 displays | 22–34 MB physical footprint with 1 display (3 displays not yet measured) | Apple M3 Pro, macOS 26.6.2 |
| App size under 25 MB | 4.8 MB on disk, 1.4 MB zipped (Universal) | — |
| Chip visible within 1 s of launch | 805 ms cold, 242 ms warm (Release) | Apple M3 Pro, macOS 26.6.2 |
| Drift under 1 s per hour | not yet measured (`Tools/measure_timer_accuracy.py`, a 60-minute run; see #33) | Apple M3 Pro, macOS 26.6.2 |

Remaining time is computed from the phase's end date on every tick, never from counted ticks, so a
late or missed tick (sleep, heavy load) cannot accumulate drift; `TimerEngineTests` cover sleep/wake
and clock jumps with a manual clock. The CPU figure is the one miss: the whole cost is the once-a-second
redraw of the pin and the menu bar chip (a Time Profiler trace is on #33), tracked in #63. Still to
measure: an M1 MacBook Air and a 2018 Intel MacBook Pro for the launch target, and a 3-display Mac
for memory.

## License

MIT, see [LICENSE](LICENSE).
