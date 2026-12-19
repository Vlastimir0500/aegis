# Root causes of native verification failures

This register covers the six `dev` runs from 2026-12-15 to 2026-12-18 whose native tests failed. It was written from the original logs, screenshots and XCTest result bundles before the presentation layer was changed again. Run 50332190562 is listed separately because macOS jobs never received a runner.

**Status words.** *Proven* means the recorded evidence shows the mechanism. *Suspected* means the evidence fits but another cause has not been excluded. *Closed* is used only after the correction has passed natively.

## Mechanisms

| ID | Kind | Mechanism | Confidence |
| --- | --- | --- | --- |
| M1 | Audit interaction, partly app layout | Apple's contrast request compares the most common colors inside the whole frame of a text, also where it is hidden. It failed where a white card met the paper (1.11 to 1), and where the part above the screen was read as black next to the dark page (1.16 to 1). | Proven. The result bundles contain the images that the audit judged. |
| M2 | App layout | Commit 867d875 clipped the mobile page 42 points above the bottom of the iPhone screen. Text was cut at an invisible line with an empty band below it. | Proven. Screenshots show cropped words. No bottom-edge finding exists in any earlier run. |
| M3 | Test | Contrast and Dynamic Type ran in one request. The Dynamic Type check rescaled the page while contrast was being judged, so fully visible dark text on white was reported. | Proven. Offsets moved during the request. Separate requests in 867d875 left no mid-screen finding. |
| M4 | Defect in Apple's audit, triggered by a scroll position | A contrast request never finishes when a text ends 2 or 3 points above the top of the screen. XCTest reports −56 after 15 seconds. The request keeps running and slows the host. | Proven by process samples and reproduced twice at the same positions. It explains all six stalls for which the layout is known. |
| M5 | Test | A fixed fraction of the viewport was used for every drag. In landscape the page moved 324 points through a 296 point viewport and skipped content. | Proven. |
| M6 | Test | The scroll range subtracted the same inset twice, so a page that could scroll was read as a page with no range. | Proven, corrected in 4caa0a7. |
| M7 | Test | Elements were looked up by index while a navigation push was replacing the page. | Proven, corrected in 4becfbc. |
| M8 | Test | A drag started on the keyboard, so the page did not move and the button below was never reached. | Proven, corrected in 40ab379. |
| M9 | App layout | A heading shared a line with a symbol and could not grow at larger text sizes. | Proven, corrected in 867d875. |
| M10 | Simulator | Dark appearance was requested but the active window stayed light, or the simulator did not start. | Proven for the state. Corrected by reading the appearance back. |
| M11 | Hosted runner | GitHub did not allocate a macOS runner. | Proven by GitHub's own annotation. |

## Register

| Run | Failure | Evidence | Cause | Correction | Regression |
| --- | --- | --- | --- | --- | --- |
| 49696232845 | iPad `check-strong 0-1` contrast on the example message | Frame starts at y 39.5, behind the bar | M1 | Page redesign | Edge positions in the geometry suite, native `testAuditProtection` |
| 49696232845 | iPad `check-strong` and iPhone `missing-message` stalled at 0 | Reported range excludes the insets twice | M6 | Done | `GeometryRegression.swift` |
| 49696232845 | iPhone window did not become dark | Explicit assertion in the test | M10 | Done | `test_appearance.py` |
| 49739080711 | iPad `check-strong 0-1` contrast on the example message | Frame starts at y 55.5, behind the bar | M1 | Page redesign | As above |
| 49739080711 | iPad "No matches found for Element at index 1" | Raised during a push | M7 | Done | Area inventory cases in `GeometryRegression.swift` |
| 49739080711 | iPhone ran no tests | No test case lines in the log | M10 | Done | `test_appearance.py` |
| 49965567374 | iPhone "unreachable look", then two dependent failures | Button at y 611 under the keyboard | M8 | Done | Keyboard cases in `GeometryRegression.swift` |
| 49965567374 | iPhone `dark-protection 0-2` "Things to notice" | Frame y 50 to 77, behind the bar | M1 | Page redesign | Native `testDarkAppearance` |
| 49965567374 | iPhone `check-strong 0-1` error −56 | 15 seconds after the app's last answer | M4 | See below | `edges()` with the recorded positions |
| 50042445967 | iPhone "Check who is contacting you" text clipped, four stops | Same element at every stop | M9 | Done | Native Dynamic Type audit |
| 50042445967 | iPhone recovery and protection, iPad home, protection and `check-strong` contrast on visible text | Frames inside the viewport, ink on white | M3 | Done | `test_verification.py` requires separate requests |
| 50042445967 | iPhone `dark-protection 0-1` "I already replied, tapped or paid" | Frame y −36 to 24, above the bar | M1 | Page redesign | Native `testDarkAppearance` |
| 50339844948 | iPhone `message-cues 0-1` and `check-strong 0-3` guidance text | Text cut at y 832 | M2 | Remove the clip | Contract in `structure.py` |
| 50339844948 | iPhone `recovery opened` "I paid with gift cards, cash or crypto" | Row y 816 to 897, cut at 832 | M2 | Remove the clip | As above |
| 50339844948 | iPhone `protection 0-1` "You can review these texts separately" | Frame y 102 to 145, cut at 124 | M1 | Page redesign | Native `testAuditProtection` |
| 50339844948 | iPhone `dark-protection 0-1` "I already replied, tapped or paid" | Frame y −36 to 24, above the bar | M1 | Page redesign | Native `testDarkAppearance` |
| 50339844948 | iPhone `largest-home 0-4` "Something went wrong" | Frame y 16 to 261, cut at 124 | M1 | Page redesign | Native `testLargestTextStillWorks` |
| 50339844948 | iPad `largest-home 0-3` "Someone to ask" | Frame y 35 to 214, cut at 98 | M1 | Page redesign | Native `testLargestTextStillWorks` |
| 50339844948 | iPad `check-strong 0-1` and `dark-protection 0-1` error −56 | Service silent for 15 seconds | M4 | See below | `edges()` with the recorded positions |
| 50339844948 | iPhone landscape `missedInterval(0, 324)` | Viewport height 296 | M5 | Distance from the real viewport | Landscape cases in `GeometryRegression.swift` |
| 50332190562 | macOS jobs cancelled without steps | Runner annotation | M11 | Bounded retry in `ci.py` | `test_only_retry_confirmed_allocation` |

## Why earlier repairs did not hold

1. Each repair moved content by a few points at the stop that had failed. The next text at an edge then failed instead. The snapping added in 867d875 also changed how far a person's own scrolling travelled, only to suit the audit.
2. The iPhone and iPad files were separated, but both used the same clipped surface, so both had M1 and the iPhone gained M2.
3. Error −56 was treated as chance. No record showed what the service was doing while it was stalled.

## Is any colour wrong?

The ink is not. `PixelContrast.swift` read the original captures of runs 50042445967 and 50339844948. Every flagged text that was fully visible measured between 8.2 and 19.4 to 1, and 4.5 is required. The combination of surfaces was wrong. White cards on off-white paper differ by about 1.1 to 1, so the edges of the cards were hard to see in any case.

## What run 50433152601 measured

A temporary test visited 33 scroll positions on an iPhone 17 simulator with iOS 27.2 and printed every text frame and finding. It was not release evidence and has been removed.

| Text position | Frames | Reported |
| --- | --- | --- |
| Fully visible | 202 | 0 |
| In the navigation bar | 33 | 0 |
| Crossing the bottom edge | 21 | 0 |
| Crossing the top edge | 22 | 9 |
| Hidden above the top edge | 27 | 6 |

1. **Lazy pages did not help.** Rows that had left the screen kept their frames, the same texts were reported, and the page length changed while scrolling. The idea was dropped.
2. **The pale area decides.** Reported frames held at least 3.8 times more pale surface than ink, with three exceptions in 49 frames. One unreported frame measured 4.6. The row "Let your iPhone help too" was reported twice at 1.3 while it lay behind the glass Settings button.
3. **Drags are exact when slow.** At 250 points per second the page moved 10 points less than the finger and stayed there. The earlier drags at 500 points per second added momentum.
4. **No −56 occurred** in 61 iPhone requests. One request took 14.6 seconds. At that moment the host needed more than 10 seconds to list its processes, so that delay came from the host. The iPad job ended when the simulator could not terminate the app on a similarly slow host. Its remaining pages were not measured.

## Corrections now in the source

| Mechanism | Correction | Regression |
| --- | --- | --- |
| M1 | iPhone and iPad use one opaque surface with outlines of at least 4.5 to 1. Bar buttons have no halo. The Mac is unchanged. | Contract in `structure.py`, all native audits |
| M1 | Stops avoid texts that cross the top of the screen or the bar. At the end of a page the audit may step back through blank space only, recorded as `AEGIS_EDGE`. Every finding still fails. | `edges()`, `test_verification.py` |
| Sweep | Each drag aims at a computed position, and an overshoot is brought back. | Simulation in `edges()` |
| M2 | Content runs to the bottom of the window. Clipping and scroll snapping were removed. | Contract in `structure.py` |
| M4 | Stops avoid the position that never finishes. Interrupted requests are not repeated, and any −56 fails the run. | `edges()` with the recorded positions, `test_verification.py` |
| M5 | Drag length comes from the visible area, with no momentum. | Landscape heights in `edges()` |
| All | The test reads the captured pixels at every stop and fails below 4.5 to 1. The release gate requires this receipt for every stop. | `pixelContrast()` in `GeometryRegression.swift`, `test_verification.py` |

None of these is closed until the native suites pass on one commit.

## What runs 50437903792 and 50446934484 showed

Run 50437903792 at `d980ffd` was the first full run of the new design. The Mac and the engine passed. All 90 pixel checks on iPhone and iPad passed. Four problems remained.

1. **Error −56, three times on iPad.** Samples of the test service show Apple's `_topColorsForImageData` counting colors. Two requests were still running 12 minutes after they had been reported as expired. Each repeated request stalled as well. The third error was a Dynamic Type request on the same loaded host. It is probably a consequence.
2. **One contrast finding on iPhone in dark mode.** The image saved by the audit shows no app text. It shows black above the screen and the system status bar. The same kind of image exists for the dark findings of runs 50042445967 and 50339844948.
3. **A gap in landscape.** One drag of 18 points moved the page 92 points. The cause is unknown. Fourteen similar drags were exact in the next run.
4. **Too many gestures at the largest text size.** Dynamic Type requests returned a 7514 point page to its top.

Run 50446934484 was a temporary diagnostic and is not release evidence. Both iPad pages stalled again at the same offsets, 240 and 1405. After a move of 6 to 10 points the same request finished in less than a second. Across 103 measured positions, the only three stalls were the only three positions with a text ending 2 or 3 points above the screen. The rule also explains both stalls of run 50339844948 and the one of run 49965567374, which had not been used to find it.

## Mistakes made during this work

Repeating an interrupted contrast request, introduced at `65beba8`, could not work. Both repeats stalled and added load. It has been removed.


Run 50435923971 at `65beba8` compiled, passed on the Mac and failed all five iPhone audits. Removing the old clip also removed the gap under the navigation bar. SwiftUI then extended the scroll view to the top of the window, behind the bar. The existing geometry assertion stopped every audit before contrast was tested, as intended. The gap is restored on pages and on the combined rehearsal pane, and `structure.py` now requires it.

## Limits

- The pixel check measures fully visible text in scroll areas. Inside a bordered button it reads the strongest mark in each row, which can be the symbol or border.
- Text hidden above the screen is not always reported. In the diagnostic, 11 dark frames that crossed the top edge passed. The condition that selects them is unknown, so the sweep avoids all of them where the layout allows it.
- Very tall text at the largest size can cross the top edge at every possible stop.
- The simulator cannot replace a review with VoiceOver on a real device.
