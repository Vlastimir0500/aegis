# Accessibility report

Results of the last full run are in `docs/results/verification.json`.

## Design

| Need | What AEGIS does |
|---|---|
| Low vision | All text follows the system text size, up to the largest accessibility size. At those sizes layouts change from columns to rows, and the guidance and practice phone scroll together |
| Contrast | 15 color pairings, each in light, dark, and both high-contrast modes, are checked by `tools/contrast.py`. Text has at least 4.5:1 and outlines at least 3:1. Nothing is faded, even during a demonstration |
| Blindness | Labels, headings, and states for VoiceOver. Focus moves to each new goal. Help is announced, and the control it suggests carries a hint. AEGIS stays silent so that two voices never overlap |
| Tremor or limited reach | Controls are at least 60 points high, or 76 or 92 by choice. No drags, long presses, or double taps are needed |
| Reduced motion | Screens change without animation. Demonstrations use a still pointer |
| Deafness | Everything spoken is also written |
| Memory and attention | One goal at a time, always visible, and repeatable |
| Pace | No countdowns. Waiting is never counted against anyone |
| Color blindness | Help is shown by outline, pointer, and words, never by color alone |

## Automated audit

`AEGISUITests` runs Apple's accessibility audit on 36 screens, on iPhone and iPad. They include every step of the first version of all five rehearsals. It covers contrast, hit regions, clipped text, text scaling, labels, and traits. Any finding on any screen fails the run, and none is filtered out. Each screen is judged after it settles, not during a transition. The audit runs where the screen opens and again after every half screen of scrolling, to the end.

A word cut in half by the edge of a scrolling area cannot be judged, so a finding there is deferred. It is dropped only if the same element, at the same place in the content, was also audited while fully in view. Otherwise the test fails.

A separate test completes a whole payment at the largest text size.

### What the first audits found

| Finding | Cause | Fix |
|---|---|---|
| Low contrast on many practice controls | Demonstrations faded the other controls | Nothing is faded |
| Low contrast on "Help me" | It was disabled, and so grayed, at full help | Always available. It repeats the help |
| Small target, fixed text size, low contrast | "Stop for now" was a toolbar item | A full-size button in the page |
| Small target | The three help dots were an element of their own, 12 points tall. Found by removing one part of the screen at a time | The dots are decoration, and the words beside them carry the meaning |
| Clipped text | The status line and step count shared one row at every text size | Two rows when one does not fit |
| Low contrast on a choice at the bottom edge | The last choice was cut in half by the edge of the screen | Tighter spacing, so every choice is visible at once on a standard iPhone |
| Low contrast under the bars | Pages showed through, blurred | The bars are solid |
| Found by eye in the screenshots | The demonstration pointer crossed other controls, and was missing with Reduce Motion | It appears at its target, moving or still |

The icon-only repeat button was also given words. Segmented pickers and a slider, whose text does not grow, became full-size rows.

## Not yet checked

- Use by people who rely on VoiceOver, Voice Control, Switch Control, or Full Keyboard Access. An audit finds missing labels. It cannot tell whether a task makes sense by ear.
- Physical devices, including haptics and speech.
- An automated audit of the Mac version. Its behavior is tested, but the audit runs on iPhone and iPad only.
- The navigation bar title and back button are drawn by the system, which limits how far they grow.
