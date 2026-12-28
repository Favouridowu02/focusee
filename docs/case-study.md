# Focusee: dimming a whole Mac without getting in the way

![Focusee's landing page, with one bright window on a dimmed desktop](cover.png)

Focusee keeps the window you're using bright and darkens everything behind it. It sounds like one black rectangle. Most of the work was in making that rectangle impossible to notice, and in making the app easy to understand.

**Made by:** Favour Idowu  
**Built with:** Swift, AppKit, SwiftUI, Claude Code  
**Inspired by:** HazeOver, the best-known app of this kind

## Prove the risky part first

An app can't draw between another app's windows unless macOS lets it, so I started with a prototype and no interface. It answered three questions:

- **Can a window sit directly beneath another app's window?** Yes, using only public APIs.
- **Does it need permission?** No. The order of windows is readable without any.
- **Can it notice every switch?** Not quite. macOS announces a change of app, but not a change between two windows of the same app.

That last answer shaped the product. Accessibility access closes the gap, but asking for it on first launch puts people off. Focusee works without it, checking the window order four times a second while you're active and every two seconds when you aren't. Accessibility is an optional upgrade.

## No flicker

Moving a single dimming layer makes the whole background flash. Focusee uses two for each screen: the old one fades out while the new one fades in.

Two layers that each fade evenly still produce a dip in the middle, so the second is calculated from the first to keep the combined darkness constant. In a test that switches windows as fast as every 50 ms, about 1,000 readings of the background came back at exactly 50%.

## The bug that got past the tests

Every test passed. Then I put Chrome in full screen, and the page I was reading went dark.

There were two causes. Chrome's full screen window is really several windows, so the check for "one window fills the screen" missed it. And in full screen, macOS places the dimming in front of the app instead of behind it.

My test had used a simple, one-piece window. The fix came with a test window built like Chrome's, and a rule that applies everywhere: if the dimming ever lands in front of the active window, it's removed at once.

## Working, but hard to understand

The first version did its job, and I still got lost in it. I switched it off without realising. I couldn't tell whether it was broken or just in full screen. I couldn't find it in the menu bar.

So the second version is mostly about words.

![The menu bar panel, headed "Keeping Finder bright"](panel.png)

| Before | After |
|---|---|
| An icon that looked slightly different when off | "Dimming is off. All your windows look normal." |
| Nothing happening in full screen | "Nothing to dim in full screen. Dimming comes back on your desktop." |
| "Light Mode 74%" | "How dark should everything else get?", with pictures |
| "Fade: None" | "When I switch windows, the change is Instant" |
| "Accessibility access (optional)" | "Switch faster between windows of the same app" |
| "⌃⌥⌘F" | "Control + Option + Command + F" |

The welcome also changed from a page to read into something to do: choose a strength and watch your own windows change. Its last button opens the panel, so nobody has to hunt for the icon.

## Where it stands

| | |
|---|---|
| Following you to another app | usually under 50 ms |
| Processor use | under 1% |
| Memory | 20 to 40 MB |
| Unit tests | 28 |
| Checks on the real screen | 19 |

Measured on a MacBook Pro with M1 Pro, macOS 26.5.

I chose the second version from my own use, which isn't evidence that it's better for everyone. The next step is the [A/B test](ab-test.md) I've prepared, with about ten people using each version for three days.
