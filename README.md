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

The shared scheme passes `--pin-spike`, which shows the bare floating panel from the pin spike (issue #4)
until the real pin window controller lands.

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
| `Pinfocus/Settings` | `SettingsStore`, `UserDefaults`-backed with registered defaults |
| `Pinfocus/Shortcuts` | Global shortcut names and handlers (KeyboardShortcuts package) |
| `Pinfocus/Pins` | Floating pin panels (M2); the spike panel lives here for now |
| `Pinfocus/MenuBar` | Status item chip and popover (M3) |
| `Pinfocus/Sounds` | `SoundPlayer` (M4) |
| `Pinfocus/Onboarding` | First-launch flow (M5) |
| `Pinfocus/Resources` | Asset catalog |

Global shortcuts: start/pause ⌃⌥P, skip ⌃⌥S, show/hide pins ⌃⌥H.

## License

MIT, see [LICENSE](LICENSE).
