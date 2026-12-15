# Accessibility evidence and review plan

**Release status remains open until the exact candidate passes native verification.** The counts here describe the test source. Check the corresponding run, test logs and screenshots before recording results. A source scan cannot demonstrate that the interface works with VoiceOver or that rendered text fits.

## Evidence from an earlier build

The [targeted iPhone run on 5e6cc2b](https://github.com/Vlastimir0500/aegis/actions/runs/49302855100) recorded 16 failures in Xcode 27.1. Five involved hit areas, ten involved clipping, and one involved contrast. The audit could not identify the affected elements. Removing the status area in a diagnostic build left a clipping finding. Removing the count left a hit-area finding. These observations implicated the shared guide. They did not identify the cause of every failure.

The review screenshot in that run showed a partly visible Cancel row. That image alone cannot establish the cause of the contrast finding. All three categories require a clean rerun. The code now separates the step count when space is limited, treats the dots as decoration next to a written status, and retains full contrast during presses. A candidate fix is a reason to retest.

The [Xcode 27.2 story diagnostic on 51f7f5e](https://github.com/Vlastimir0500/aegis/actions/runs/49346793656) built the iOS targets and passed one iPhone interaction test. Mac failed the final count assertion. iPad timed out when reading a snapshot. This filtered test did not run the accessibility audits or resolve the earlier 16 findings. The Mac change preserves the exact count check and adds explicit labeling and diagnostic output. The app now defers speech creation. A new run is required.

## Automated coverage

[Apple’s audit](https://developer.apple.com/documentation/accessibility/performing-accessibility-audits-for-your-app) runs with all supported categories. Every reported issue fails, including issues without an identified element and findings near a scroll boundary. The suite has no dismissal list. iOS records the opening viewport, seeks the top of each scroll view, then audits after half-height drags until observed positions stop changing. It fails when the scan reaches its limit or a region is too small to examine. Scroll detection relies on the accessibility tree, so the end of a scan still needs visual corroboration.

The test suite defines **47 iOS audit checkpoints** for each simulator family. Some checkpoints revisit a layout at a different moment. The count does not imply 47 distinct views or a pass. The two launcher checks can see the same state on a slow simulator.

| iOS test group | Checkpoints | What is exercised |
|---|---:|---|
| Rehearsal | 11 | Light portrait home, payment introduction, launcher twice, people, keypad, review, final confirmation, summary, progress and explanation |
| Other rehearsals | 18 | Every first-layout step of delivery (5), video (5), bill payment (5) and unfamiliar prompt (3) with help |
| Story and messages | 8 | Story opening, cues, break and early finale, message entry, drill, drill feedback and settings |
| Recovery | 3 | Correction, repeated help and stopped rehearsal |
| Message results and empty progress | 4 | Empty progress, missing text, no familiar cues, pressure cues |
| Display configurations | 3 | Largest accessibility keypad, dark delivery message and landscape bill launcher |

The largest-text test checks SwiftUI received accessibility size 5 before completing a payment. Appearance and orientation tests check the active configuration. On Mac, a separate [native audit](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/performaccessibilityaudit(for:_:)) covers the opening views of Home, Settings, the demonstrated payment launcher and the payee list. It does not sweep all Mac scroll positions.

Nine interaction tests run on all platforms. They include both story outcomes, separation of the story from personal progress, assisted and independent payments, correcting an amount, returning after leaving, stopping, message review and the eight-item drill. Named attachments are evidence for the specific run that produced them. UI tests use in-memory data and disable automatic narration.

## Design review

| Need | Implementation | Check on Apple hardware |
|---|---|---|
| Large text and short windows | Semantic fonts, stacking rows, a single scrolling rehearsal when needed and persistent keypad anchors | Inspect long names, amounts, warnings, summary rows, four-phone trail and ring in narrow windows |
| Contrast | Light, dark and increased-contrast asset variants. Pressed controls gain outlines. The contrast script checks catalog pairs | Inspect actual rendered controls, navigation bars, focus, the pointer and disabled screenshot picker |
| VoiceOver | Step headings, announced help, target hints, spoken descriptions of the trail and focused results. The app stops synthesized speech when VoiceOver starts | Verify reading order, announcements, interrupted speech and correction recovery with hints on and off |
| Motor access | Custom practice controls have a 60, 76 or 92 point minimum height. Optional suggestions occur between tasks. System navigation follows platform sizing | Measure width and height, reachability, keyboard focus and unintended touches |
| Motion | The pointer remains still and step and ring animations are disabled with Reduce Motion | Toggle Reduce Motion mid-session and repeat the story |
| Pace and comprehension | Help may be requested again. Guidance is written as well as spoken. Actual and planned assistance are distinguished | Try pauses, changed speech speed, audio interruption, leaving and returning |

## Remaining manual matrix

1. On iPhone and iPad, repeat each rehearsal at default and maximum text, portrait and landscape, light and dark, then with Increase Contrast and Reduce Motion. Include iPad compact multitasking widths and Mac window resizing. Inspect every scroll edge and partially visible control. Check all alternate flow steps, mismatched reviews and similar names.
2. Try the four assistance levels, the quiet offer, a correction, erasing and retyping an amount, stopping before and after a step, repeating, and each larger-button choice. Confirm no pointer obscures a word and no new step leaves its instructions offscreen.
3. Test all story branches, including skipping before practice. Inspect empty progress, practiced, new-layout and delayed progress, each explanation, all settings, erase confirmation and cancellation, storage failure and relaunch. On Mac, begin a rehearsal in a second window before erasing. Confirm both windows return home and leaving the older rehearsal cannot restore cleared data.
4. Use fictional input only. Check empty, short, long, non-English and cue-bearing text, screenshot cancellation, disabled reading state, failed recognition, successful recognition, edits during reading and Clear. Exercise both drill responses, both cue outcomes and completion.
5. Repeat with VoiceOver, Voice Control, Switch Control and Full Keyboard Access. Check speech and haptics on physical hardware. Record commit, OS, device, orientation, text size, assistive settings, reproduction steps, findings and follow-up evidence. User research with older adults is still needed.
