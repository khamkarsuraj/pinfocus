# Changelog

## 0.2 (unreleased)

Sync (#102): the running timer on your iPhone, iPad and other Macs.

- Settings › Sync: share the timer through your iCloud account, pick which devices get it, and choose how the iPhone and iPad reminder comes back after "Not now" (once per focus, again after 5 minutes, again after 10 minutes). Off by default; nothing leaves your iCloud account
- Pinfocus for iPhone and iPad: a view-only companion. While the Mac's focus runs, a minute on the phone brings up a full-screen reminder over the app you're in, with the time left and a "Not now" button, through Screen Time. Breaks, pauses and stops lift it. No notifications, no Live Activity, nothing in the Dynamic Island
- Other Macs with Sync on show the same timer in their pins and chip; any control there takes it over. Each Mac can opt out of following
- The device list and toggles are cached, so Settings › Sync is filled on launch before iCloud answers
- Settings › Sync: "Sync other MacBooks" toggle, an "Apple Devices" list, and a remove button on each device that asks first
- Settings › Timer: the default lengths are 30 / 5 / 15 minutes and 4 rounds, listed under "Defaults" with a Restore button
- Pins and the pointer countdown drop their window shadow in dark mode, where it looked like a black border around the glass

## 1.0.0 (unreleased)

Initial release.

- Floating pin on every display, or a single pin on the display you drag it to; visible over full-screen apps, never steals focus
- Three pin sizes: Mini (just the time), Compact (time and ring) and Regular (ring, round and hover controls); opacity 40–100 %
- Menu bar chip with a popover for start, pause, restart, skip, show pins and Settings, over full-screen apps too; menu-bar-only mode
- Focus, short break, long break and rounds per set, all adjustable
- Three bundled sounds (bell, chime, singing bowl) and a soft tick through the last five or ten seconds
- A countdown beside the pointer, on any screen, for the last five or ten seconds before a break starts or ends
- Five-step onboarding with a phone-time estimate and suggested lengths
- Light and dark appearance, Reduce Motion, Increase Contrast, Reduce Transparency, VoiceOver labels
- App icon in Default, Dark, Clear and Tinted looks; on macOS 26 it follows the system icon style
- Launch at login
- No account, no analytics, no network
