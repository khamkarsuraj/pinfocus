# App Store listing — Pinfocus 1.0

Everything App Store Connect asks for, in the order it asks. Character limits are Apple's.

## App information

| Field | Value |
| --- | --- |
| Name (30) | Pinfocus |
| Subtitle (30) | Pomodoro timer, always in view |
| Bundle ID | app.pinfocus.mac |
| SKU | pinfocus-mac |
| Primary category | Productivity |
| Secondary category | Utilities |
| Age rating | 4+ (no questionnaire item applies) |
| Price | Free, no in-app purchases (decided in #36) |
| Availability | All territories |
| Copyright | 2026 Suraj Khamkar |

## Version information

**Promotional text** (170)

A floating pin shows your Pomodoro timer over every app, even full-screen ones, and never steals focus. Three gentle sounds, a menu bar chip, no account, no tracking.

**Description** (4000)

Pinfocus is a Pomodoro timer that stays where you can see it.

A small floating pin shows the time left in your focus or break, with a ring that fills as the phase runs. It sits over whatever you are working in, full-screen apps included, and never takes focus away from your work: clicking it does not switch apps, and the controls only appear when you hover.

A chip in the menu bar shows the same time, so the pin is optional. Click the chip for the popover: start, pause, skip, show or hide the pins, and open Settings. Prefer a bare menu bar? Turn on "Menu bar only" and the pins and the Dock icon go away.

ON EVERY DISPLAY
Each display gets its own pin, placed where you left it. Pins come back after sleep, after a display is unplugged and plugged in again, and after switching Spaces.

GENTLE SOUNDS
A bell, a chime or a singing bowl marks the end of a phase, and a soft tick counts down the last ten seconds. Pick a sound for focus and another for breaks, set the volume, or turn them off.

YOUR TIMINGS
Focus, short break, long break and the number of rounds per set are all yours to set. 30/5/15 with four rounds is the default.

A SHORT START
First launch asks three questions about how often you reach for your phone, shows how much of your working day that adds up to, and suggests lengths to start with. Skip it if you like.

MADE FOR MAC
Light and dark appearance, Reduce Motion, Increase Contrast and Reduce Transparency are all respected. Every control has a VoiceOver label. Launch at login is one checkbox away.

PRIVATE BY DESIGN
Pinfocus has no account, collects nothing, and never connects to the internet. Your settings and your onboarding answers stay on your Mac. The source is open under the MIT license.

**Keywords** (100, comma-separated, no spaces after commas)

pomodoro,focus,timer,productivity,menu bar,floating,study,work,break,tomato,concentration,deep work

**What's New** (release notes)

Initial release.

**Support URL**: https://github.com/khamkarsuraj/pinfocus/issues
**Marketing URL**: https://khamkarsuraj.github.io/pinfocus/
**Privacy Policy URL**: https://khamkarsuraj.github.io/pinfocus/privacy/

## Screenshots

Mac screenshots must be 1280×800, 1440×900, 2560×1600 or 2880×1800. Five, in this order, each 2880×1800 (Retina 1440×900):

1. **Pin over a full-screen app**: a pin over a full-screen notes app, timer running. Caption: "A timer that stays in view."
2. **Menu bar chip and popover**: the chip with the popover open. Caption: "Or keep it in the menu bar."
3. **Two displays**: a pin on each. Caption: "One pin on every display."
4. **Settings › Sounds**: the Sounds tab. Caption: "Three gentle sounds."
5. **Onboarding result**: the phone-time estimate step. Caption: "See where the hours go."

`Tools/appstore_screenshots.sh` composes the 2880×1800 frames from the real views into `AppStore/screenshots/`
(generated, not committed; see `PinfocusTests/AppStoreScreenshotTests.swift`). Each frame is shown in a real
window and captured from the window server, so Liquid Glass renders as it does in the app; it needs a Retina
display of at least 1440×900 pt. The PNGs are opaque sRGB (App Store Connect rejects an alpha channel).
The notes app, the code window, the menu bar and the desktop pictures around the real views are drawn for
the shot.

## App Privacy

**Data Not Collected.** Pinfocus has no analytics, no crash-reporting SDK of its own, no account and
no network code. Verified for 1.0 by:

- `grep -rE "URLSession|NSURLConnection|import Network|CFNetwork|WKWebView" Pinfocus` finds nothing
- `otool -L Pinfocus.app/Contents/MacOS/Pinfocus` lists only `/System/Library` and `/usr/lib`
- No third-party packages (`Package.resolved` is empty since the shortcuts package was removed)
- The sandbox entitlements contain neither `network.client` nor `network.server`

All of the above is about the App Store build (`Pinfocus.xcodeproj`). The direct-download build is a
separate project (`PinfocusDirect.xcodeproj`) that adds Sparkle and `network.client` for update
checks; none of it is compiled into or linked with the build submitted here.

The only data stored is `UserDefaults` in the app's sandbox container: timer lengths, pin
positions, sound choices, appearance, and the three onboarding answers.

## App Review notes

Pinfocus is a menu bar app (LSUIElement). On first launch it shows a five-step onboarding window;
"Skip" on step 1 goes straight to the timer. There is no account and nothing to sign in to.

The floating pin is an `NSPanel` with `.nonactivatingPanel`, `level = .floating` and
`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`, all public AppKit. It never
activates the app and is hidden from the window cycle. To test it over a full-screen app: start the
timer from the menu bar chip's popover, then put Safari into full screen (green button). The pin stays
visible in the corner; clicking it does not leave full screen. "Show pins" in the popover hides it.

"Check for Updates…" in Settings › About opens the App Store's Updates page
(`macappstore://showUpdatesPage`); the app has no update mechanism of its own.

Launch at login uses `SMAppService.mainApp` (System Settings › General › Login Items lists
"Pinfocus"). Sounds play through `AVAudioPlayer` from bundled files. The app is sandboxed with no
entitlements beyond the sandbox itself and makes no network requests.

Contact for review questions: the App Store Connect account email.
