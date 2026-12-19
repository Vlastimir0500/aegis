# Accessibility evidence and review plan

The [root cause register](ROOT_CAUSES.md) holds the current findings, corrections and open questions. The sections below are the history of earlier runs.

**The current candidate has no complete native accessibility pass.** The counts below describe the tests in source. A result applies only to the commit, device and settings in its evidence. The 59 captures from 4689ae8 include the first native scam-check and recovery screens. They predate the current fixes. Neither a static check nor a simulator audit establishes how well the app works with assistive technology on real hardware.

## Mobile reading surfaces after run 50042445967

[Run 50042445967](https://github.com/Vlastimir0500/aegis/actions/runs/50042445967) tested `40ab3795`. Portable checks, 128 engine tests and both focused Mac tests passed. The iPhone keyboard and no-cues test passed. Both mobile devices failed the protection and dark appearance tests. The full matrices did not run.

All 81 mobile audit requests returned without service errors. The [iPhone bundles](https://github.com/Vlastimir0500/aegis/actions/runs/50042445967/artifacts/17112671471) recorded seven contrast failures, four clipping reports for “Check who is contacting you” and a failed assertion after cue selection. The [iPad bundles](https://github.com/Vlastimir0500/aegis/actions/runs/50042445967/artifacts/17110028636) recorded 17 contrast failures and one potentially inaccessible text finding without an element or frame.

On iPhone the dark reply action spanned y −36 to 24, above the reading surface at y 124. The element capture contained no text. On iPad the recording shows content moving during the combined audit at `check-strong 0-2`. The normalized offset changed from 813 to 721. A later legible capture cannot establish what the audit sampled. No finding is waived.

The revised source routes by device family. iPhone and iPad each own their scroll bounds, keyboard behavior and guide rows. The iPhone cue text can use the full card width and grow vertically. Both mobile suites check viewport geometry and request contrast first, then the remaining checks, then text clipping and Dynamic Type together at each stop. The three groups must cover the full audit. Retest the reviewed guide row and the guide at maximum text size as well as keyboard entry, cue selection, dark appearance and landscape.

Native verification of these changes is pending. Release requires the focused regressions and two distinct, consecutive successful full qualifications on the same `dev` commit. The release controller checks GitHub jobs and artifact digests for both runs. A rerun cannot count as a second qualification.

## iPhone investigation at 4becfbc

[Run 49965567374](https://github.com/Vlastimir0500/aegis/actions/runs/49965567374) passed the engine, portable checks, both focused Mac methods and all three focused iPad methods. The three iPhone methods failed. The remaining device suites did not run. The [two iPhone XCTest bundles](https://github.com/Vlastimir0500/aegis/actions/runs/49965567374/artifacts/17077116447) have a combined archive SHA-256 of `5966de445d43655713bd1f720343b1dc9ccba3ad136dff7993f989bcef3a7b2b`.

| Failure | Native evidence | Required retest |
|---|---|---|
| Look and noCues | Hierarchy attachment 67 shows the keys at y590–816 and a prediction strip starting at 546. Twenty gestures began at 669.34. The scroll offset never changed and Look was never pressed. | Start in the trailing page margin inside the keyboard-adjusted viewport. Tap the enabled, hittable button and verify both the uncertainty text and its complete scroll audit. |
| Audit timeout | At offset 308 the contrast phase began without a recorded end. The AX service returned −56 after 15.034 seconds with a 65-second XCTest wait budget. The trace does not identify a specific element. | Require separate contrast, remaining and Dynamic Type completions at each result position. One interrupted contrast request can be repeated only for −56 with no finding and identical foreground result geometry. Preserve a screenshot and the timeout in the log. Any finding or repeated interruption fails. |
| Dark heading | At offset 617 the heading spanned y50.33–76.67 under the 116-point bar. The issue attachment shows only chrome. The opening PNG shows ink on paper at 16.07 to 1. | Keep the compact warning and short example together at rest. Check the heading at opening, selection and intermediate stops, then audit all the way to the bottom. The opening color ratio cannot clear the failed native audit. |

The isolated iPhone job runs these three methods before the interaction and accessibility matrices. All groups must pass on the same revision and attempt.

## Three-run root-cause matrix

The [sequential run](https://github.com/Vlastimir0500/aegis/actions/runs/49537135926) stopped after 110 minutes at `4689ae8`. The [first parallel run](https://github.com/Vlastimir0500/aegis/actions/runs/49696232845) took 13 minutes 52 seconds at `d300648`. The [next parallel run](https://github.com/Vlastimir0500/aegis/actions/runs/49739080711) took 14 minutes 9 seconds at `4caa0a7`. The short runs stopped before full qualification. Their times cannot predict full-suite duration.

| Failure and category | Previous evidence and attempted fix | Evidence at 4caa0a7 | Required retest |
|---|---|---|---|
| Mac clicks and framing, XCTest | Empty application bounds and offscreen story controls. Use the window and require a hittable center. | Both focused tests passed again. All 16 Mac screenshots match the previous run byte for byte. | Preserve window framing. Run all 11 Mac cases, including all six audit checkpoints. |
| Excess scrolling, XCTest | The first scan relied on accessible descendants. Its replacement added bar insets to the already usable container. iPhone stopped at 0/121 and iPad at 859/965. | iPad raw content 1933 minus usable height 1074 gave 859. The same sweep now reached 0, 441 and 859. | Retain the fixed geometry. The iPhone case did not run. Recheck that short page and the software keyboard on iPhone. |
| Dark appearance, simulator and harness | Changing XCTest device style before or after launch still yielded light Home. The next attempt used a separate dark process. | iPhone boot finished after 91 seconds, including 67 seconds of migration. The initial appearance read timed out at 30 seconds. No UI test began. The cause inside CoreSimulator is unknown. | Run ordinary tests first on fresh CI devices, bound service polling, check the requested and observed style and actual SwiftUI heading. Fail on timeout or unverified restoration. |
| Marked text, SwiftUI layout and accessibility | The earlier checker had contrast issues even at a fully visible position. At d300648 the unselected message crossed the navigation boundary. Strengthening the font and separating card padding reduced the AX frame from 81 to 49 points. | The 441-point stop still cut through the text. The selected passage was fully visible with no finding. The color measurements below do not resolve the audit. | Keep short passages together at rest, retain free scrolling for long passages, check geometry at each stop, and audit both unselected and selected states on both appearances. |
| Missing index, XCTest navigation | Positional queries assumed the same scroll-view count after an audit. | iPad lines 505–531 show the outgoing result and incoming recovery together. Their content heights were 1933 and 850. Only the 850-point page remained at the second query. | Wait for the destination control and departing control. Require two matching snapshots for the intended roles, then query those roles anew. Test the transition and genuine two-pane rehearsal separately. |
| Lost evidence, CI | The original timeout interrupted iPad. Parallel jobs kept logs and selected images, but omitted raw test bundles. | Seven artifacts, eight executed jobs, no uploaded `.xcresult`. The iPhone job had no test results to export. | Preserve available failed XCTest bundles separately by SHA, attempt and segment. Each appearance invocation needs its own successful summary. Never qualify from failed, skipped or partial groups. |

### Contrast and message geometry

The [latest Apple artifact](https://github.com/Vlastimir0500/aegis/actions/runs/49739080711/artifacts/16971612846) has SHA-256 `51e8fbaa21b993fdfea72b9ae0cc3a592bcb3fb092f48929ab85d9c9dd6246f3`. At line 393 in `ipad.log`, the AX text spans 55.5–104.5 points and the bar ends at 86. The obstruction covers 30.5 of 49 points (62%). The background above the boundary is toolbar paper. No claim about Apple’s internal contrast algorithm follows from that observation.

The following ratios use the committed sRGB assets. The static gate checks normal text before rounding against the [4.5 to 1 threshold](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html). Check [non-color cues](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html) separately.

| Foreground and surface | Light | Dark | Light high contrast | Dark high contrast |
|---|---:|---:|---:|---:|
| Ink on card | 16.48 | 13.86 | 18.76 | 17.65 |
| Ink on paper | 14.86 | 16.07 | 21.00 | 21.00 |
| Ink on soft accent | 13.93 | 12.26 | 19.00 | 16.39 |
| Ink on soft caution | 14.60 | 12.80 | 19.58 | 17.02 |
| Ink on soft alert | 13.85 | 13.65 | 18.95 | 17.92 |
| Quiet ink on card | 7.61 | 8.52 | 11.44 | 13.40 |
| Quiet ink on paper | 6.86 | 9.88 | 12.81 | 15.94 |
| Alert on card | 7.43 | 7.88 | 9.22 | 11.49 |
| Accent on card | 7.61 | 8.90 | 9.70 | 13.07 |
| Accent on paper | 6.86 | 10.32 | 10.86 | 15.56 |

Sampling the visible line in `audit-check-strong-0-1.jpg` gave about 17.42 to 1 against nearby white. The two selected regions of `40-marked-message.jpg` measured about 14.77 and 14.92 to 1. These are estimates from dark stroke pixels in resized, compressed screenshots. Neither dark nor increased-contrast rendering is demonstrated by these JPEGs. The soft alert fill against the card is only 1.19 in light and 1.02 in dark. The app also uses bold emphasis, underlining, an outlined selected cue with a changed icon, selected traits and an explicit spoken selection value.

Scroll targeting was removed on 19 December 2026. It moved a person's own scrolling to suit the audit and did not prevent the findings. See the [root cause register](ROOT_CAUSES.md).

## Focused mobile regressions on d300648

[Run 49696232845](https://github.com/Vlastimir0500/aegis/actions/runs/49696232845) took 13 minutes 52 seconds on 16 December 2026. The engine passed 128 tests, both Mac regressions passed and Linux verification passed. The two simulator builds succeeded. The iPad launcher audit passed. Both iPhone methods and the iPad protection method failed. The remaining interaction and accessibility matrices never ran. This is a focused result, not full device qualification.

[Artifact 16953708552](https://github.com/Vlastimir0500/aegis/actions/runs/49696232845/artifacts/16953708552) has SHA-256 `d7efcd60f2af41a35b4a9600a67bf00e43bdbd26d51eacfa9f2653fc243c9588`. Line numbers refer to combined device logs. The 16 Mac, two iPhone and two iPad images are diagnostic.

| Failure | Observed evidence | Repair to verify |
|---|---|---|
| Missing message on iPhone, lines 171–207 | The page stayed at 0/121 through both drag tracks. The last button and bottom space are visible in `audit-incomplete-missing-message.jpg`. | Report raw mobile dimensions. Normalize the offset at the top and compare content height to usable container height, without adding the two insets again. |
| Light Home after requesting dark, iPhone lines 223–275 | XCTest requested dark at 18.53 seconds. `audit-missing-dark-home.jpg` is still light after the full wait. No specific simulator cause is established. | Set and read the simulator style before a separate dark XCTest invocation on the same build. Check both the device and the actual SwiftUI heading. Preserve the original setting and both XCTest summaries. |
| Marked message on iPad, lines 344–379 | The opening audit had no finding. At 441 points the flagged frame was y=39.5…120.5, crossing the opaque bar’s edge near y=86 in `audit-check-strong-0-1.jpg`. Visible dark strokes on white cannot rule out a contrast defect. | Give the actual text an opaque background and medium weight. Keep card margins outside its accessibility frame. Preserve the full sweep and check the selected passage with its entire frame visible. |
| Strong result on iPad, lines 394–440 | `audit-incomplete-check-strong.jpg` shows the last button and bottom padding. After an audit shifted the offset to 721, the next drag reached 859 again. Neither track reached 965. | The 106-point discrepancy matches the estimated 86 + 20 point insets. Regression tests reconstruct this case and the short iPhone page. Log raw dimensions to test the inference. A stationary gesture or a shrinking range never qualifies as proof of completion. |

These repairs still require a clean mobile retest. A push to `dev` runs the affected methods in `focus-iphone` and `focus-ipad` before starting the remaining matrices. No finding was filtered at that time. The Mac scroll calculation and existing Mac scenarios remain unchanged.

## Recovered Apple evidence

| Commit and run | What ran | What remains unresolved |
|---|---|---|
| [5e6cc2b on Xcode 27.1](https://github.com/Vlastimir0500/aegis/actions/runs/49302855100) | A targeted iPhone audit reported five hit-area, ten clipping and one contrast failure | The audit supplied no affected elements. Hiding the guide status left clipping. Hiding the count left a hit-area issue. Those diagnostic builds help locate the problem but cannot establish a fix |
| [51f7f5e on Xcode 27.2](https://github.com/Vlastimir0500/aegis/actions/runs/49346793656) | The iOS test build and a single independent story test on iPhone passed | The Mac count assertion failed. An iPad snapshot timed out. The filter excluded audits |
| [1733fcd on Xcode 27.2](https://github.com/Vlastimir0500/aegis/actions/runs/49440641797) | All 102 engine tests and the iOS test build passed. Nine Mac interaction tests passed, including both story outcomes. The artifact contains 27 named Mac screenshots | The first Mac audit found an undescribed element on Home. The iPhone 17 log ends during the suite after multiple failures. This artifact has no iPad result |

The iPhone log from 1733fcd contains **426 clipping reports, 120 contrast failures and 80 near misses** from Apple’s audit. A single finding can appear many times as the test scrolls. These figures count log entries. They do not establish the number of distinct defects. Contrast reports include the payment review, bill review and video call, plus the story cues and independence page. Keep every report open until a clean rerun and visual review.

Fourteen scroll scans reached the 40-move guard. Some repeated the same visible words at identical coordinates. A message audit timed out with code `-56` and the stopped-video test could not find its summary heading. Both failures need reproduction. The old Mac log mentions a group before reporting the missing description but does not identify its exact source.

## Findings from run 49537135926

[Run 49537135926](https://github.com/Vlastimir0500/aegis/actions/runs/49537135926) tested `4689ae8` on Xcode 27.2, macOS 27.0.1 and iOS simulator runtime 27.2. GitHub preserved [artifact 16885939300](https://github.com/Vlastimir0500/aegis/actions/runs/49537135926/artifacts/16885939300) after the 110-minute job was cancelled. Its SHA-256 is `309439c0066ebadd8823ff71288ea5f644555ceba81dc8cc8c92a88b5a58f44a`. The archive contains 66 files. All 128 engine tests and the simulator build passed. There is no successful native record.

| Target | Passed | Failed | Interrupted | Audit starts | Completed checkpoints | Images |
|---|---:|---:|---:|---:|---:|---:|
| Mac | 7 | 4 | 0 | 1 | 0 | 17 |
| iPhone 17 | 12 | 8 | 0 | 268 | 11 | 42 |
| iPad Air 11-inch M4 | 2 | 3 | 1 | 106 | 24 | 0 |

Counts use named XCTest cases across every launch. The iPad suite stopped in the payment audit. Unstarted methods contribute nothing. Repeated audit starts count separate attempts at a position.

| Evidence | Diagnosis and change to verify |
|---|---|
| Mac Home, group at (22,31) with size 980×674 | The unnamed group spans the window. Navigation now exposes an explicitly named group with children. Confirm the actual accessibility tree. Both reported Home captions now use full-strength ink. |
| Mac scroll view at (22,83), 980×622, followed by an empty intersection | The Mac application frame was unsuitable as a clipping rectangle. Use the window bounds. The story was below the viewport at both failed clicks. Require the control center inside its own region before tapping. |
| iPhone six scroll limits, 1,984.6 case-seconds | Comparing accessible descendants before and after one drag did not prove progress across audits. Measure the view’s own offset and range across successive audited positions. A repeated or skipped interval fails. |
| iPhone 17 after typing, iPhone log lines 7204–7223 | The button needed a scroll while XCTest reported the full 402×874 page. A drag from 73% of the usable height could land on a docked keyboard. After typing, clip the viewport to the keyboard’s upper edge before finding a tap or drag point. Test both software and hardware keyboard modes. |
| Recovery chooser still visible after the landscape tap | Prove orientation before navigation and require the recovery progress control before auditing. Capture the full iOS screen so rotation is visible. |
| Dark Home identifier absent | The old test changed appearance before terminating the previous process. Switch after launch and require the new SwiftUI heading. The old run did not reach a dark screen audit. |
| Both mobile no-cue audits timed out with code -56 | The capture showed enlarged input controls including a blank paste control. The exact OS timeout cause is unknown. Results now occupy their own page state with explicit Edit and Clear. Retest both entry and results. |
| iPad two marked-message reports and 38 reports on the same code cue at the same coordinates | The marked text now keeps opaque ink, uses underline and adds emphasis to the selected wording. The cue heading has an explicit foreground and heavier weight. The count does not prove 40 distinct defects. All reports remain open until a clean audit. |
| iPad first launch failed after 477.574 seconds | XCTest timed out before any control interaction. The workflow now waits for simulator boot, isolates device jobs and preserves individual logs. No evidence establishes a specific hardware bottleneck. |

## Layout changes awaiting native verification

The guide uses two lines when its status and step count do not fit in one. Payment details stack from Extra Large. Launcher choices and guidance buttons stack from Extra Extra Large. Text in shared action buttons, the practice phone header and the outcome heading has room to wrap.

Stop or Skip stays outside the scrolling phone on ordinary portrait layouts. It sits below guidance in split layouts and below combined scrolling at large text sizes. Very short windows retain an inline button so the scrolling content has room. Test both layouts with a wrapped button title, immediately after Begin, after help and after an incorrect choice. A moving button is one plausible cause of the older missing heading. A clean Apple retest is still required.

The concern meter distinguishes filled steps from outlined empty steps. Static calculations for the three tint and background pairs in all four appearances gave at least 4.5:1 for the outline. The previous translucent fill gave approximately 1.4:1 to 2.1:1 using sRGB channel blending. Confirm every concern level on the device, including its spoken value and a wrapped heading at the largest text size.

## What to retest

- Inspect Home, Settings and the rehearsal columns for unnamed groups on Mac. The app now labels navigation, controls and scroll regions. Check that each child still has its own name.
- Inspect the shared guide on every step. The visible count includes “Step”, matches its spoken wording and can move below the status. Confirm the count, assistance status, hint, correction and next action stay readable together.
- Recheck video details, review facts, cue quotations and progress labels in both appearances. Stronger foreground colors still need rendered contrast checks, including at partially scrolled edges.
- Stop immediately and again after help appears. Check the visible summary and its accessibility identifier. Compare the text and value reported by macOS.
- Compare the first and last content on every scrolling page with the audit log. Investigate a stationary control, stalled gesture or missing viewport before accepting the result.

## Automated coverage in source

Ten interaction tests run on each platform. They cover two story outcomes, assisted and independent payment, correction, returning, stopping, message analysis, the drill and the protection path through recovery and a trusted person. The contact test checks that a review identifies the recipient and describes an empty message, then cancels without opening another app. Tests use a disposable in-memory store and disable automatic narration.

Each iPhone and iPad suite requests **20 tests and 61 named audit checkpoints**. The unaided launcher test selects Longer and Let me try first in Settings. It fails if a hint appears during that inspection. It then requests help and checks whether Stop stayed in reach at the same height. A separate fresh launch checks the automatic demonstration.

| iOS group | Checkpoints | Scope |
|---|---|---|
| Payment rehearsal | 11 | Light portrait Home, introduction, launcher before help and during automatic help, payee list, keypad, review, confirmation, summary, progress and explanation |
| Other rehearsals | 18 | Every first-layout step of delivery, video and bill payment, five each, plus three unfamiliar prompt steps |
| Story and messages | 8 | Story opening, cues, break, early finale, message entry, drill, feedback and settings |
| Correction and stopping | 3 | Story correction, repeated help and stopped rehearsal |
| Protection | 9 | Examples, strong concern, recovery menu, ongoing contact steps, empty and saved trusted lists, text review, Home with a saved person and iPhone settings guide |
| Message results and progress | 4 | Empty progress, missing input, no familiar cues and pressure cues |
| Display configurations | 8 | Largest Home, protection, guide and keypad, dark protection and delivery, landscape first aid and bill launcher |

The largest-text test checks that SwiftUI received accessibility size 5 and completes a payment. Separate tests check the active appearance and orientation. The **11 Mac tests** include one audit test with six scroll sweeps covering Home, message result, payment recovery, Settings, the demonstrated payment launcher and the payee list. These six checks sample the Mac experience. They do not cover the full mobile test matrix.

The tests request [Apple’s full accessibility audit](https://developer.apple.com/documentation/accessibility/performing-accessibility-audits-for-your-app) and return `false` for every reported issue, with one exception since 19 December 2026. A contrast finding on text that is partly or fully hidden becomes a debt, and the same text must then pass the audit where it is fully shown. The [root cause register](ROOT_CAUSES.md) gives the evidence and the exact rule. Findings without elements, near misses and edge findings remain failures. The handler records a description and the element type, identifier, label and frame when available. Inspect both logs and captures.

The opening viewport receives the full audit. During UI tests the SwiftUI scroll views publish rounded vertical offsets and ranges through automation identifiers. These identifiers carry no message text and have no spoken value. Each exposed scroll area must reach the top and bottom with overlapping samples. Two points allow for rounding. An unreadable or stalled view, a skipped interval, an interrupted audit, 40 positions without reaching the bottom or exceeding the gesture budget fails the sweep. The tests preserve the first failure and capture diagnostics. The portable geometry regression covers the Mac frame failure, offscreen controls, repeated offsets, missing geometry and gaps. It cannot verify the SwiftUI geometry callbacks on Apple hardware.

## Device review still required

1. Run every rehearsal on iPhone and iPad at default and maximum text, portrait and landscape, light and dark. Include Increase Contrast, Reduce Motion, compact iPad widths, a hardware keyboard and narrow Mac windows. Inspect each scroll edge and both columns. Look for clipping, overlap, low contrast, obscured focus and controls reachable only by swiping.
2. Try all four assistance levels, the quiet offer, repeated help, narration on and off, the three button heights of 60, 76 and 92 points, and a declined size suggestion. Check actual width and height, including navigation, keypad, small icons, disabled controls and the pressed state. Try similar names, an incorrect amount, erase, correction, stopping and resuming. A pointer must never cover words or intercept taps.
3. Complete and skip Asha’s story. Compare planned help with the actual unaided count and confirm personal progress is unchanged. Inspect empty, practiced, new-layout and delayed progress, each explanation, settings, failed storage, canceled and completed erasure, relaunch and multiple Mac windows.
4. With fictional data, check all five examples and all four concern levels. Test empty input, long text, eight and more distinct addresses, non-English words, wrapping, quotation selection and Clear. Exercise screenshot selection, cancellation, disabled reading state, failed and successful recognition, and edits during reading. Check both drill answers and the final summary.
5. Walk all eight recovery branches and check then uncheck every step. Test invalid phone numbers, disabled Save, three people, removal and cancellation. Review both call and text recipients and cancel before any handoff. Check that protection guide ticks change only the checklist. Repeat with large text and long names.
6. Repeat the main routes with VoiceOver, Voice Control, Switch Control and Full Keyboard Access. Check focus on headings, help, corrections, results and dismissal. Listen for duplicated speech and interruption on backgrounding. Confirm actionable labels, selected traits and guidance that remains understandable without color, audio, motion or haptics.

Record the commit, build, OS, hardware, assistive settings, orientation, text size, steps, expected behavior, actual behavior and evidence for each issue and retest. A study with older adults is still needed to assess usability and comprehension.
