<p align="center"><img src="docs/icon.png" width="112" alt=""></p>
<h1 align="center">Focusee</h1>
<p align="center"><b>Your attention is limited. Spend it on one window.</b><br>A free Mac menu bar app that dims everything except the window you're using.</p>
<p align="center"><a href="https://favouridowu02.github.io/focusee/"><b>Try it in your browser</b></a></p>
<p align="center"><img src="docs/demo.gif" width="820" alt="A desktop with five windows. When Focusee turns on, all but one go dark, and the bright one changes as each window is clicked."></p>

- **Follows you.** The light usually moves within 50 ms of switching apps, with no flicker.
- **Explains itself.** The menu bar panel says what it's doing and why: "Keeping Safari bright", "Nothing to dim in full screen", "Paused".
- **Stays out of the way.** Clicks pass straight through, and it can pause or turn itself off for the apps you choose.
- **Keeps to itself.** No account, no tracking, no network access, and no permissions required.

Swift, AppKit and SwiftUI. No dependencies. macOS 14 or later, Apple silicon and Intel.

**[Read the case study](docs/case-study.md)** for the problems behind it and how they were solved.

<img src="docs/settings.png" width="420" alt="Focusee settings, with pictures for Gentle, Medium and Strong dimming and a slider each for Light Mode and Dark Mode">

## Install

Download the DMG from the [latest release](../../releases/latest), open it and drag Focusee to Applications. This version isn't notarized by Apple, so macOS blocks it the first time: try to open it once, then go to System Settings › Privacy & Security and click Open Anyway.

## Build

You need Xcode or the Command Line Tools (`xcode-select --install`).

```
scripts/build.sh          # build/Focusee.app
scripts/dmg.sh            # build/Focusee-1.1.dmg, for Apple silicon and Intel
scripts/site.sh           # build/site, the landing page with the DMG
```

`scripts/dmg.sh` explains how to sign and notarize a public release. Without a signing identity, macOS treats every rebuild as a new app and asks for Accessibility access again.

Every push to `main` runs the unit tests, builds the DMG and publishes the landing page to GitHub Pages.

## How it works

A black, click-through window sits directly beneath the active window. When focus moves:

1. `FocusTracker` hears about it from macOS.
2. `WindowServer` reads the order of the open windows. This needs no permission, because it doesn't include their contents.
3. `Planner` decides which window stays bright and how dark the rest should be.
4. `DisplayOverlay` moves the dimming and fades it.

| Folder | What's in it |
|---|---|
| `Sources/FocuseeCore` | The decisions: planning, fades, settings and wording. No AppKit, so it's fully unit tested. |
| `Sources/Focusee` | The app: windows, tracking, panel, settings and shortcuts |
| `Sources/Probe`, `Sources/TestWindows` | Tools that check the real app from outside |
| `site` | The landing page, in plain HTML, CSS and JavaScript |

## Tests

```
scripts/test.sh                                     # unit tests
scripts/build.sh --test-apps && scripts/verify.sh   # checks the real app on screen
```

The second one switches between test windows and reads the actual window order and opacity from macOS. It waits until nobody is using the Mac.

## Known limitations

- Nothing is dimmed in full screen or Split View. macOS places the dimming in front of full screen apps instead of behind them, so Focusee stays out.
- Without Accessibility access, switching between two windows of the same app takes about a quarter of a second to show.
- Clicking the desktop while a Finder window is in front dims around that window, because the two cases look the same from outside.
- A small window centred exactly over a larger one from the same app is treated as its dialog, so both stay bright.

There is also an [A/B test kit](docs/ab-test.md) for comparing the current interface with the first one.

## License

[MIT](LICENSE). Made by Favour Idowu.
