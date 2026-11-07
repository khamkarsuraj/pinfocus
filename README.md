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

On launch the app shows a chip in the menu bar and a floating pin on every display (or the menu bar
display only, when “All displays” is off). Click the chip for the popover; right-click it for a
minimal menu. “Menu bar only” in Settings › General hides the pins and the Dock icon. There is no
main window; pins and the menu bar chip are the UI. Settings has General, Timer, Pins, Appearance
and Sounds tabs; every change applies live.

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
| `Pinfocus/Sounds` | `SoundPlayer` (plays the chosen sound when a phase ends) and the `BundledSound` list |
| `Pinfocus/Onboarding` | First-launch flow (M5) |
| `Pinfocus/Resources` | Asset catalog and the three bundled sounds (`Sounds/`, with `LICENSES.md`) |
| `Tools` | `generate_sounds.py`, which synthesises the bundled sounds (numpy + afconvert) |

## License

MIT, see [LICENSE](LICENSE).
