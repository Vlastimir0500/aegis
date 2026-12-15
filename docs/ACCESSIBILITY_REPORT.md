# Accessibility evidence and review plan

**The current candidate has no complete native accessibility pass.** The counts below describe the tests in source. A result applies only to the commit, device and settings in its evidence. The historical captures predate the new protection screens. Neither a static check nor a simulator audit establishes how well the app works with assistive technology on real hardware.

## Recovered Apple evidence

| Commit and run | What ran | What remains unresolved |
|---|---|---|
| [5e6cc2b on Xcode 27.1](https://github.com/Vlastimir0500/aegis/actions/runs/49302855100) | A targeted iPhone audit reported five hit-area, ten clipping and one contrast failure | The audit supplied no affected elements. Hiding the guide status left clipping. Hiding the count left a hit-area issue. Those diagnostic builds help locate the problem but cannot establish a fix |
| [51f7f5e on Xcode 27.2](https://github.com/Vlastimir0500/aegis/actions/runs/49346793656) | The iOS test build and a single independent story test on iPhone passed | The Mac count assertion failed. An iPad snapshot timed out. The filter excluded audits |
| [1733fcd on Xcode 27.2](https://github.com/Vlastimir0500/aegis/actions/runs/49440641797) | All 102 engine tests and the iOS test build passed. Nine Mac interaction tests passed, including both story outcomes. The artifact contains 27 named Mac screenshots | The first Mac audit found an undescribed element on Home. The iPhone 17 log ends during the suite after multiple failures. This artifact has no iPad result |

The last iPhone log contains **426 clipping reports, 120 contrast failures and 80 near misses** from Apple’s audit. A single finding can appear many times as the test scrolls. These figures count log entries. They do not establish the number of distinct defects. Contrast reports include the payment review, bill review and video call, plus the story cues and independence page. Keep every report open until a clean rerun and visual review.

Fourteen scroll scans reached the 40-move guard. Some repeated the same visible words at identical coordinates. A message audit timed out with code `-56` and the stopped-video test could not find its summary heading. Both failures need reproduction. The old Mac log mentions a group before reporting the missing description but does not identify its exact source.

## Layout changes awaiting native verification

The guide uses two lines when its status and step count do not fit in one. Payment details stack from Extra Large. Launcher choices and guidance buttons stack from Extra Extra Large. Text in shared action buttons, the practice phone header and the outcome heading has room to wrap.

Stop or Skip stays outside the scrolling phone on ordinary portrait layouts. It sits below guidance in split layouts and below combined scrolling at large text sizes. Very short windows retain an inline button so the scrolling content has room. Test both layouts with a wrapped button title, immediately after Begin, after help and after an incorrect choice. A moving button is one plausible cause of the older missing heading. A clean Apple retest is still required.

## What to retest

- Inspect Home, Settings and the rehearsal columns for unnamed groups on Mac. The app now labels navigation, controls and scroll regions. Check that each child still has its own name.
- Inspect the shared guide on every step. The visible count includes “Step”, matches its spoken wording and can move below the status. Confirm the count, assistance status, hint, correction and next action stay readable together.
- Recheck video details, review facts, cue quotations and progress labels in both appearances. Stronger foreground colors still need rendered contrast checks, including at partially scrolled edges.
- Stop immediately and again after help appears. Check the visible summary and its accessibility identifier. Compare the text and value reported by macOS.
- Compare the first and last content on every scrolling page with the audit log. Investigate a stationary control, stalled gesture or missing viewport before accepting the result.

## Automated coverage in source

Ten interaction tests run on each platform. They cover two story outcomes, assisted and independent payment, correction, returning, stopping, message analysis, the drill and the protection path through recovery and a trusted person. The contact test checks that a review identifies the recipient and describes an empty message, then cancels without opening another app. Tests use a disposable in-memory store and disable automatic narration.

Each iPhone and iPad suite requests **20 tests and 60 named audit checkpoints**. The unaided launcher test selects Longer and Let me try first in Settings. It fails if a hint appears during that inspection. It then requests help and checks whether Stop stayed in reach at the same height. A separate fresh launch checks the automatic demonstration.

| iOS group | Checkpoints | Scope |
|---|---|---|
| Payment rehearsal | 11 | Light portrait Home, introduction, launcher before help and during automatic help, payee list, keypad, review, confirmation, summary, progress and explanation |
| Other rehearsals | 18 | Every first-layout step of delivery, video and bill payment, five each, plus three unfamiliar prompt steps |
| Story and messages | 8 | Story opening, cues, break, early finale, message entry, drill, feedback and settings |
| Correction and stopping | 3 | Story correction, repeated help and stopped rehearsal |
| Protection | 9 | Examples, strong concern, recovery menu, ongoing contact steps, empty and saved trusted lists, text review, Home with a saved person and iPhone settings guide |
| Message results and progress | 4 | Empty progress, missing input, no familiar cues and pressure cues |
| Display configurations | 7 | Largest Home, protection and keypad, dark protection and delivery, landscape first aid and bill launcher |

The largest-text test checks that SwiftUI received accessibility size 5 and completes a payment. Separate tests check the active appearance and orientation. The **11 Mac tests** include one audit test with six scroll sweeps covering Home, message result, payment recovery, Settings, the demonstrated payment launcher and the payee list. These six checks sample the Mac experience. They do not cover the full mobile test matrix.

The tests request [Apple’s full accessibility audit](https://developer.apple.com/documentation/accessibility/performing-accessibility-audits-for-your-app) and return `false` for every reported issue. Findings without elements, near misses and edge findings remain failures. The handler records a description and the element type, identifier, label and frame when available. Inspect both logs and captures.

On iOS and Mac the test audits the opening viewport and seeks the top of each exposed scroll view. It audits again after each half-height drag on iOS or scroll of up to 160 pixels on Mac. It compares visible text and controls by type, name or identifier and vertical position. It allows two points of jitter and ignores ordering changes and moving scroll indicators when deciding whether content moved. This affects navigation only. It never filters audit results. A missing or unobservable area or reaching the movement limit fails the test. Each screen needs a completion receipt and a count of positions for every area. The release gate rejects missing, repeated or incomplete counts. A thrown audit error preserves the screen name, position and a diagnostic capture. A gesture that does not move content can still resemble the end of a page. Manual inspection must verify the bottom and nested regions.

## Device review still required

1. Run every rehearsal on iPhone and iPad at default and maximum text, portrait and landscape, light and dark. Include Increase Contrast, Reduce Motion, compact iPad widths, a hardware keyboard and narrow Mac windows. Inspect each scroll edge and both columns. Look for clipping, overlap, low contrast, obscured focus and controls reachable only by swiping.
2. Try all four assistance levels, the quiet offer, repeated help, narration on and off, the three button heights of 60, 76 and 92 points, and a declined size suggestion. Check actual width and height, including navigation, keypad, small icons, disabled controls and the pressed state. Try similar names, an incorrect amount, erase, correction, stopping and resuming. A pointer must never cover words or intercept taps.
3. Complete and skip Asha’s story. Compare planned help with the actual unaided count and confirm personal progress is unchanged. Inspect empty, practiced, new-layout and delayed progress, each explanation, settings, failed storage, canceled and completed erasure, relaunch and multiple Mac windows.
4. With fictional data, check all five examples and all four concern levels. Test empty input, long text, eight and more distinct addresses, non-English words, wrapping, quotation selection and Clear. Exercise screenshot selection, cancellation, disabled reading state, failed and successful recognition, and edits during reading. Check both drill answers and the final summary.
5. Walk all eight recovery branches and check then uncheck every step. Test invalid phone numbers, disabled Save, three people, removal and cancellation. Review both call and text recipients and cancel before any handoff. Check that protection guide ticks change only the checklist. Repeat with large text and long names.
6. Repeat the main routes with VoiceOver, Voice Control, Switch Control and Full Keyboard Access. Check focus on headings, help, corrections, results and dismissal. Listen for duplicated speech and interruption on backgrounding. Confirm actionable labels, selected traits and guidance that remains understandable without color, audio, motion or haptics.

Record the commit, build, OS, hardware, assistive settings, orientation, text size, steps, expected behavior, actual behavior and evidence for each issue and retest. A study with older adults is still needed to assess usability and comprehension.
