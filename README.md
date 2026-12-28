<img src="docs/icon.png" width="96" alt="">

# Focus

A macOS menu bar app that dims everything behind the window you're using. Requires macOS 14 or later, on Apple silicon or Intel.

<img src="docs/settings.png" width="420" alt="Focus settings: Gentle, Medium and Strong dimming, with a slider each for Light Mode and Dark Mode">

## Features

- Smooth dimming that follows the active window, with clicks passing straight through
- Separate strength for Light and Dark Mode, and an adjustable fade
- Global shortcuts: ⌃⌥⌘F turns dimming on or off, ⌃⌥⌘↑ and ⌃⌥⌘↓ change the strength
- Hold Fn to lift dimming for a moment
- Several displays: one bright window overall, or one on each display
- Apps that turn dimming off while you use them
- A menu bar panel that says what Focus is doing, with a pause for 15 minutes or an hour
- No account, no analytics, no network access

## Install

Open the DMG and drag Focus to Applications.

If the build isn't notarized, macOS blocks it the first time. Try to open it once, then go to System Settings › Privacy & Security and click Open Anyway.

## Build and run

You need Xcode or the Command Line Tools (`xcode-select --install`). There are no other dependencies.

```
scripts/build.sh
open build/Focus.app
```

`scripts/build.sh --universal` builds for Apple silicon and Intel. `scripts/dmg.sh` does the same and packs it into `build/Focus-1.1.dmg`; the script explains how to sign and notarize a public release. Set `SIGN_IDENTITY` to sign with a Developer ID and `VERSION` to set the version. The bundle identifier is at the top of the script.

Quit HazeOver and similar apps first, or both will dim the screen.

## Permissions

None are required. Accessibility is optional: with it, macOS reports window switches directly. Without it, Focus checks the window order four times a second while the Mac is in use and every two seconds otherwise.

Builds are ad hoc signed by default, so macOS treats each rebuild as a new app and Accessibility has to be granted again. Signing with a real identity avoids that.

## Layout

- `Sources/FocusCore`: decides what gets dimmed. No AppKit, fully unit tested.
- `Sources/Focus`: overlays, window tracking, shortcuts, menu and settings. `DimmingEngine` knows nothing about the UI, so automation can drive it later.
- `Sources/TestWindows`, `Sources/Probe`: development tools used by `scripts/verify.sh`.

## Tests

- `scripts/test.sh` runs the unit tests.
- `scripts/build.sh --test-apps && scripts/verify.sh` checks the real app from outside. It takes over window focus, waits until nobody is using the Mac, and reports `UNTESTED` if it keeps getting interrupted.

## A/B test

Version B is the interface in normal builds. A is the original from version 1.0. `scripts/ab.sh` builds both, with local usage counts, to compare them. See [docs/ab-test.md](docs/ab-test.md).

## Known limitations

- Clicking the desktop while a Finder window is the frontmost window dims around that Finder window, because the two cases look the same to other apps.
- Sheets are recognised by position. A small window centred exactly over a larger one from the same app is treated as a sheet, so both stay bright.
- Split View isn't dimmed. macOS places the dimming in front of full screen apps instead of behind them, so Focus stays out of full screen Spaces.
- Without Accessibility, switching between windows of one app takes up to about 0.3 seconds to show.
- The menu bar looks slightly darker while dimming is on, because the wallpaper behind it is dimmed.
