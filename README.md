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
Sounds, Sync and About tabs; every change applies live.

The command above builds without signing (`CODE_SIGNING_ALLOWED=NO` is what CI passes). The iCloud
and push entitlements that Sync needs make Xcode ask for a provisioning profile otherwise. The team is
set in the project, so building from Xcode once registers the Mac, creates the development profile and
turns the iCloud and push capabilities on for the App ID; after that, `xcodebuild` can sign too.

### Sync with iPhone, iPad and other Macs

Settings › Sync shares the running timer through the user's iCloud account (the CloudKit private
database in the container `iCloud.app.pinfocus`; nothing leaves the account and there is no server of
ours). It is off by default. The Mac that starts a timer writes one `Timer` record; every device with
Sync on keeps a `Device` record, which is what the device list in Settings shows. A database
subscription delivers a silent push on every change, so nothing polls.

- **iPhone and iPad** run the `PinfocusiOS` target: a view-only screen, and the focus reminder. While the
  Mac's focus phase runs, a Screen Time usage monitor counts phone use; after a minute the app shields
  every app, which makes iOS cover the one in use with a full-screen panel: the time left and a "Not now"
  button. "Not now" lifts the shield (the Home Screen is only dimmed while the panel is due) for the rest
  of the focus, or until 5 or 10 more minutes of phone use, as chosen on the Mac. Breaks, pauses, stops
  and the end of the phase lift it too. No notifications and no Live Activity. The app asks for Screen
  Time access on first launch and needs the Family Controls entitlement, which Apple grants per app
  (#116). iOS 16.1 or later.
- **Other Macs** with “Follow timers started on other Macs” on show the same countdown in their pins
  and chip; any control there takes the timer over.

```sh
xcodebuild -project Pinfocus.xcodeproj -scheme PinfocusiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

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

### Releasing

Pushing a `v0.1`-style tag matching `MARKETING_VERSION` (or running the Release workflow by hand)
builds both channels, with the run number as the build number:

- **TestFlight**: `Pinfocus` archived with Apple Distribution and uploaded to App Store Connect.
- **Direct download**: `PinfocusDirect` archived with Developer ID, notarized and stapled, wrapped in a
  DMG that is notarized again, signed for Sparkle with the private key, and published as a GitHub
  Release holding `Pinfocus-<version>.dmg`, a `Pinfocus.dmg` copy (the stable
  `releases/latest/download/Pinfocus.dmg` link on the site) and `appcast.xml`. The Pages workflow then
  redeploys the site with that appcast at the feed URL. Each release continues the previous release's
  appcast, so the feed keeps the last three versions (Sparkle's `generate_appcast` default).

The secrets the workflow needs are listed at the top of `.github/workflows/release.yml`. The DMG and
appcast steps are `Tools/make_direct_release.sh`, which also runs locally against an ad-hoc build for a
dry run (no notarization, signature from the keychain key):

```sh
Tools/make_direct_release.sh path/to/Pinfocus.app /tmp/direct-release
```

## Tests

```sh
xcodebuild -project Pinfocus.xcodeproj -scheme Pinfocus -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
swift test --package-path PinfocusCore
```

Tests use Swift Testing and live in `PinfocusTests` and `PinfocusCore/Tests`. The timer tests drive a
`ManualClock` and a `ManualTickSource`, so sleep/wake and clock jumps are simulated without waiting; the
Sync tests drive `SyncEngine` with an in-memory store, so no iCloud account is involved.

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
| `Pinfocus/Sync` | `SyncController`: publishes this Mac's timer and follows another Mac's |
| `Pinfocus/Settings/SyncSettingsView.swift` | Settings › Sync: the iCloud toggle, reminder frequency and device list |
| `PinfocusCore` | Swift package shared with iOS: the timer's value types, `PinTimeFormatter`, `TimerSnapshot`, `SyncDevice`, `SyncEngine`, `CloudKitSyncTransport`, and the focus shield (`FocusShield` policy and copy, `ShieldStateStore`, `ShieldSystem` for the Screen Time calls) |
| `iOS` | Pinfocus for iPhone and iPad: the screen, Screen Time access and the shield controller |
| `iOSShieldUI`, `iOSShieldAction`, `iOSActivityMonitor` | The three Screen Time extensions: the panel over the app in use, its "Not now" button, and the monitor that raises the shield after the minute (or interval) of use and lifts it at the end of the phase |
| `iOSSupport` | The iOS targets' Info.plist additions and entitlements |
| `Pinfocus/Resources` | Asset catalog and the bundled sounds (`Sounds/`, with `LICENSES.md`) |
| `Tools` | `generate_sounds.py` (bundled sounds), `generate_app_icon.swift`, `measure_performance.sh` and `measure_timer_accuracy.py` (the numbers below), `appstore_screenshots.sh` (App Store screenshots from the real views) |
| `AppStore` | Listing copy, review notes and the privacy answers for App Store Connect; `screenshots/` is generated and not committed |
| `site` | The landing page and privacy policy, deployed to GitHub Pages by `pages.yml` |

## Performance

Targets from the PRD, measured on a Release build with `Tools/measure_performance.sh` (CPU, memory,
size, launch) and `Tools/measure_timer_accuracy.py` (drift). Numbers from 2026-11-14 on an Apple M3 Pro
(one display), macOS 26.6.2:

| Target | Measured | Pass |
| --- | --- | --- |
| CPU under 1 % average with a pin visible and the timer running | **1.16 %** over 10 min with one regular pin, after the popover had been opened and closed (0.0 % while paused or idle); see #63 | No, 1.1–1.2 % |
| Memory under 60 MB with pins on 3 displays | 35 MB physical footprint, flat from minute 5 to minute 60 of a focus phase; Leaks shows nothing from the app (1 display; 3 displays not measured) | Yes (1 display) |
| App size under 25 MB | 7.1 MB on disk, 3.0 MB zipped (Universal); 4.5 MB / 2.4 MB for the arm64 slice the App Store delivers | Yes |
| Chip visible within 1 s of launch | 541–548 ms on the first launch after a build, 180–206 ms warm (Release) | Yes |
| Drift under 1 s per hour | **0.0 s** over a 60-minute focus phase (3600.0 s on the wall clock, polled at 0.25 s) | Yes |

Remaining time is computed from the phase's end date on every tick, never from counted ticks, so a
late or missed tick (sleep, heavy load) cannot accumulate drift; `TimerEngineTests` cover sleep/wake
and clock jumps with a manual clock. The CPU cost is the once-a-second redraw of the pin and the menu
bar chip, about 10 ms per tick (Time Profiler traces are on #33 and #63). Opening the popover once
used to add a `PopoverView` pass to every later tick, 1.1 % → 1.8 %, until the popover was released
on close. Still to measure elsewhere: an M1 MacBook Air and a 2018 Intel MacBook Pro for the launch
target, and a 3-display Mac for memory.

## License

MIT, see [LICENSE](LICENSE).
