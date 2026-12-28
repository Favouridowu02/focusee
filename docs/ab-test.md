# A/B test: which interface is better?

Both versions dim in exactly the same way. Only the interface differs.

| | A (version 1.0) | B (new) |
|---|---|---|
| Menu bar icon | Plain menu with a slider | Panel with an on/off switch, three named strengths and a slider |
| What is Focusee doing? | Icon only | Says it in words, for example "Resting in full screen", and warns if HazeOver is also open |
| Shortcuts | Change happens silently | A short message confirms it |
| Taking a break | Turn it off, and remember to turn it on again | Pause for 15 minutes or 1 hour |
| First launch | One page of information | Choose a strength while watching it on your own screen |

## Run it

1. Build both with `scripts/ab.sh`.
2. Find 10 or more people who work with several windows open. Ask them to quit other dimming apps.
3. Give half of them A first and the other half B first. People tend to prefer whatever they try second, or first, and this evens that out.
4. Each person uses one version for three working days, then the other for three. Opening one closes the other. Don't tell them which one is new.
5. After each version they choose Copy Test Results from the menu bar icon, answer the three questions and send you the text.

The counts stay on each person's Mac until they send them. They don't include app names.

## Decide

Write the rule down before you look at results. Suggested:

- **Main measure:** "Kept dimming on". Compare each person's A with their own B.
- **B wins** if at least 7 in 10 people kept dimming on as much or more with B, *and* more of them say they'd keep using B.
- **Otherwise keep A,** and use the answers to "Did anything confuse you?" to decide what to try next.

With about 10 people this shows large differences only. Treat a close result as a tie. Comments will tell you more than the counts.
