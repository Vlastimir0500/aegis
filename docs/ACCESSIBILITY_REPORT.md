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

`AEGISUITests` runs Apple's accessibility audit on 17 screens, on iPhone and iPad. It covers contrast, hit regions, clipped text, text scaling, labels, and traits. Any finding on any screen fails the run, and none is filtered out. Each screen is judged after it settles, not during a transition.

A separate test completes a whole payment at the largest text size.

### What the first audits found

| Finding | Cause | Fix |
|---|---|---|
| Low contrast on many practice controls | Demonstrations faded the other controls | Nothing is faded |
| Low contrast on "Help me" | It was disabled, and so grayed, at full help | Always available. It repeats the help |
| Small target, fixed text size, low contrast | "Stop for now" was a toolbar item | A full-size button in the page |
| Small target, clipped text | The repeat button showed only an icon | A button with words |
| Text not exposed | The help status was visible but hidden from VoiceOver | One labeled element |
| Low contrast at page edges | Pages scrolled under the bars, where the system blurs them | Pages end at the bars |
| Found by eye in the screenshots | The demonstration pointer crossed other controls, and was missing with Reduce Motion | It appears at its target, moving or still |

Segmented pickers and a slider, whose text does not grow, were also replaced with full-size rows.

## Not yet checked

- Use by people who rely on VoiceOver, Voice Control, Switch Control, or Full Keyboard Access. An audit finds missing labels. It cannot tell whether a task makes sense by ear.
- Physical devices, including haptics and speech.
- An automated audit of the Mac version. Its behavior is tested, but the audit runs on iPhone and iPad only.
- The navigation bar title and back button are drawn by the system, which limits how far they grow.
