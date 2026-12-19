# Root causes of native verification failures

This register covers the six `dev` runs from 2026-12-15 to 2026-12-18 whose native tests failed. It was written from the original logs, screenshots and XCTest result bundles before the presentation layer was changed again. Run 50332190562 is listed separately because macOS jobs never received a runner.

**Status words.** *Proven* means the recorded evidence shows the mechanism. *Suspected* means the evidence fits but another cause has not been excluded. *Closed* is used only after the correction has passed natively.

## Mechanisms

| ID | Kind | Mechanism | Confidence |
| --- | --- | --- | --- |
| M1 | App layout and audit interaction | The contrast audit judges text that is partly or wholly outside the visible scroll area. SwiftUI reports the full frame of such text, so the audit samples pixels that belong to the bar, to blank paper or to nothing. | Proven for the position. The exact sampling rule inside Apple's audit is not documented. |
| M2 | App layout | Commit 867d875 clipped the mobile page 42 points above the bottom of the iPhone screen. Text was cut at an invisible line with an empty band below it. | Proven. Screenshots show cropped words. No bottom-edge finding exists in any earlier run. |
| M3 | Test | Contrast and Dynamic Type ran in one request. The Dynamic Type check rescaled the page while contrast was being judged, so fully visible dark text on white was reported. | Proven. Offsets moved during the request. Separate requests in 867d875 left no mid-screen finding. |
| M4 | Service, possible app trigger | A contrast request returns error −56 after 15 seconds. The app answers within a second and the test service then stops making progress. | The sequence is proven. The reason is unknown. All five recorded stalls were on the message result page, so a trigger in that page is suspected. |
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
| 49965567374 | iPhone `check-strong 0-1` error −56 | 15 seconds after the app's last answer | M4 | See below | Stall recovery tests |
| 50042445967 | iPhone "Check who is contacting you" text clipped, four stops | Same element at every stop | M9 | Done | Native Dynamic Type audit |
| 50042445967 | iPhone recovery and protection, iPad home, protection and `check-strong` contrast on visible text | Frames inside the viewport, ink on white | M3 | Done | `test_verification.py` requires separate requests |
| 50042445967 | iPhone `dark-protection 0-1` "I already replied, tapped or paid" | Frame y −36 to 24, above the bar | M1 | Page redesign | Native `testDarkAppearance` |
| 50339844948 | iPhone `message-cues 0-1` and `check-strong 0-3` guidance text | Text cut at y 832 | M2 | Remove the clip | Contract in `structure.py` |
| 50339844948 | iPhone `recovery opened` "I paid with gift cards, cash or crypto" | Row y 816 to 897, cut at 832 | M2 | Remove the clip | As above |
| 50339844948 | iPhone `protection 0-1` "You can review these texts separately" | Frame y 102 to 145, cut at 124 | M1 | Page redesign | Native `testAuditProtection` |
| 50339844948 | iPhone `dark-protection 0-1` "I already replied, tapped or paid" | Frame y −36 to 24, above the bar | M1 | Page redesign | Native `testDarkAppearance` |
| 50339844948 | iPhone `largest-home 0-4` "Something went wrong" | Frame y 16 to 261, cut at 124 | M1 | Page redesign | Native `testLargestTextStillWorks` |
| 50339844948 | iPad `largest-home 0-3` "Someone to ask" | Frame y 35 to 214, cut at 98 | M1 | Page redesign | Native `testLargestTextStillWorks` |
| 50339844948 | iPad `check-strong 0-1` and `dark-protection 0-1` error −56 | Service silent for 15 seconds | M4 | See below | Stall recovery tests |
| 50339844948 | iPhone landscape `missedInterval(0, 324)` | Viewport height 296 | M5 | Distance from the real viewport | Landscape cases in `GeometryRegression.swift` |
| 50332190562 | macOS jobs cancelled without steps | Runner annotation | M11 | Bounded retry in `ci.py` | `test_only_retry_confirmed_allocation` |

## Why earlier repairs did not hold

1. Each repair moved content by a few points at the stop that had failed. The next text at an edge then failed instead. The snapping added in 867d875 also changed how far a person's own scrolling travelled, only to suit the audit.
2. The iPhone and iPad files were separated, but both used the same clipped surface, so both had M1 and the iPhone gained M2.
3. Error −56 was treated as chance. No record showed what the service was doing while it was stalled.

## Is any colour wrong?

No evidence of a wrong colour was found. The ink and paper pairs measure above 12:1 in the asset catalogue, and every finding left after M3 is on text cut by an edge. That is not a reason to ignore the findings. Cut text is a real defect in M2, and the audit must pass without filtering. An independent check of the captured pixels will test the colours without relying on the native audit.

## Questions still open before the redesign is final

A temporary diagnostic test answers these on real simulators. Its output is never release evidence.

1. Does a lazy page remove rows that have left the screen from the accessibility tree, and does that end findings above the bar?
2. Which edge positions does the contrast audit report, and which does it accept?
3. How far does a slow drag move the page, and does the page stay where it stops?
4. What are the app and the test service doing during error −56? `tools/stalls.py` samples both processes while a request is stalled.
5. Is the stall specific to the result page?
