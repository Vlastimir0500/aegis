# Verification and release

## Portable command

From a Git checkout, run `python tools/local.py` with Python 3.10 or newer and Swift 6.4.3. There are no third-party Python dependencies for verification. Results go to `build/portable`. A dirty checkout is useful for development and disqualifies the record from packaging.

- **Windows x64** requires the [Swift toolchain](https://www.swift.org/install/windows/), Visual Studio C++ Build Tools and a Windows SDK. Use a Developer PowerShell with Swift on PATH. The default direct compiler route builds the core as a DLL, links every test to Swift Testing, then builds the optimized benchmark. It uses Swift 6.4's SwiftPM test entry point for that toolchain only. The Swift compiler, strict concurrency and MSVC linker treat warnings as errors. `--swiftpm` selects Swift Package Manager instead.
- **WSL** is selected automatically on Windows when Swift is absent and the distribution can start. Alternatively, run `bash tools/linux.sh` inside WSL. It also recognizes the existing ~/toolchains layout. SwiftPM works against the checkout with an isolated temporary scratch directory. No mirror directory is erased.
- **macOS and Linux** use SwiftPM with strict concurrency and warnings as errors. The portable workflow uses standard Ubuntu compute.
- **Static-only** diagnostics use `python tools/local.py --static-only`. They never count as a release pass. UTF-8, the English development region, missing UI labels, catalog drift, accessibility hooks and dependency patterns are partial checks. They do not prove translation quality, rendered layout, complete offline operation or Apple framework compatibility.

The full run requires the Swift Testing count to match all declarations. The seeded comparisons validate all 351 experiment rows. Runtime speed, storage length and an optional historical SMS corpus are excluded from numeric replay. Python tests separately reproduce 16 vertical touch conditions and check table consistency.

The tenth required gate runs the offline `protection-fixture` command. The tooling tests check that the browser preview’s generated rules and 37 checklist steps match the Swift source. Regenerate them with `python tools/preview/generate.py`. With Node installed, run `node tools/preview/test.js` to check the JavaScript port. These browser checks cannot exercise Vision, SwiftUI or system handoff.

For a full historical replay run `python tools/local.py --corpora /path/to/SMSSpamCollection /path/to/Dataset_5971.csv`. Both paths refer to original local files from the [credited sources](PROTECTION.md). The command verifies the source file digests, compiles the current Swift sources, and checks all 11,545 records by aggregate, including duplicate exclusions. Source messages never enter the evidence folder. Reports with current corpus claims require this replay.

## Native command and CI

Use a clean Mac checkout and run `bash tools/verify.sh`. Each run selects an available iOS runtime supported by its SDK, builds once and tests both device families. A previous output directory is moved into build before execution. Raw result bundles stay on the host. The artifact includes logs, a revision record, versions, simulator destinations and named JPEGs. A separate Mac test checks native accessibility. See [the accessibility matrix](ACCESSIBILITY_REPORT.md).

A push to `dev` starts Verify on the public repository. Use `python tools/ci.py --branch dev` to follow the matching SHA. The watcher allows time for GitHub to index the run. Before using `--dispatch` for a manual run, check that no matching run already exists. The option `--portable` starts the separate Linux-only workflow. The default workflow includes its own Linux job.

1. A Linux plan job pins the revision and partitions the test methods. The engine and three device regression groups can run independently. Mac checks the independent story and protection flow. Both mobile families check protection, keyboard entry, message results, isolated dark appearance, landscape and maximum text. iPad also checks the launcher.
2. After focused checks succeed, separate interaction and accessibility jobs run the remaining methods for each device. Every method belongs to exactly one segment. Simulator jobs wait for OS boot. A failing sibling does not cancel a running matrix entry.
3. Each segment uploads its own logs and available photos, including on failures. The screenshot job indexes original JPEGs and binds them to the run, SHA and attempt. Qualification checks the Linux result, original logs, method sets, check-run IDs, toolchain, runtime, device family and image hashes. The final archive is named `apple-SHA-ATTEMPT`. A failed run may have partial logs without a qualification record.
4. Run `python tools/ci.py --failed-from PATH` to target failed completed cases on a corrected commit. Interrupted tests are listed separately. Only confirmed runner allocation failures merit bounded automatic retry, after 30, 60, 120 and 120 minutes. The watcher never retries failed assertions automatically. Filtered diagnostics cannot qualify a release.

[The first parallel run](https://github.com/Vlastimir0500/aegis/actions/runs/49696232845) at `d300648` took 13 minutes 52 seconds and stopped before the full suites because mobile regressions failed. See the [mobile diagnostics](ACCESSIBILITY_REPORT.md). The runner now separates dark testing from ordinary methods on the same simulator build, preserving both original summaries and result bundles. It uses [Apple’s simulator appearance control](https://developer.apple.com/documentation/xcode-release-notes/xcode-11_4-release-notes) and checks the simulator readback, the XCTest device and the active SwiftUI view. A failed first invocation cannot be turned into a pass by the second.

The previous [sequential run](https://github.com/Vlastimir0500/aegis/actions/runs/49537135926) started its engine at 12:12:35 UTC, iPhone at 12:19:56 and iPad at 13:20:30. The job was cancelled at 14:02:36. Investigate status across jobs and attempts before manually rerunning anything. The [accessibility report](ACCESSIBILITY_REPORT.md) gives device-level findings.

A diagnostic with `python tools/ci.py --runner macos-26-intel --platforms mac --tests testDrill` uses a different pool. For other hosts and a schema-checked Codemagic configuration, see [native options](NATIVE_OPTIONS.md). No paid capacity is requested.

## Hosted runner shortages

[Run 50332190562](https://github.com/Vlastimir0500/aegis/actions/runs/50332190562) at `867d8757` passed the portable checks and the engine. The Mac, iPhone and iPad jobs never received a runner. They have no runner name, no steps and GitHub's annotation "The job was not acquired by Runner of type hosted even after multiple attempts". They say nothing about the app. The engine used the same `xcode-27` label in the same run and started after 607 seconds, so the label, image and workflow syntax were valid.

GitHub describes these cancellations as [a capacity issue with the macOS hosted runners](https://github.com/actions/runner-images/issues/15291#issuecomment-7035028373). It cancels a job after 15 minutes without a machine, says re-running does not reliably help and gives no date for a fix. `timeout-minutes` has no effect on that wait.

| Requested, UTC | `xcode-27` jobs in this repository |
|---|---|
| 14 to 17 December, 01:00 to 13:00 | 20 of 20 started, 16 of them within 5 seconds |
| 14 and 18 December, 13:00 to 17:30 | 5 of 21 started, three of those after about 10 minutes. Four of the others were cancelled by hand within six minutes |

The sample is small and from one repository. It supports starting full runs early in the UTC day. It is not a guarantee.

Three faults in this repository made shortages worse. They are corrected here.

- GitHub gives an unallocated job the conclusion `cancelled`. The watcher read that as a person cancelling, so its allocation retry never ran. It now requires the annotation, no runner and no steps together.
- A retry used `gh run rerun`, which release qualification rejects by design. `--qualify` now starts a fresh run instead. It stops after four such runs for one commit, counted from GitHub's own history. A failed test, simulator error, unexplained cancellation or undetermined result still stops it at once. The unallocated run stays in the history and breaks any sequence of passes.
- The interaction and accessibility stages could request six macOS jobs together, seven with a late engine job. [Standard plans allow five](https://docs.github.com/en/actions/reference/limits#job-concurrency-limits-for-github-hosted-runners). Each stage now runs two at a time.

No test, assertion, audit, timeout or evidence rule was relaxed.

## Simulator readiness and diagnostics

After [run 49739080711](https://github.com/Vlastimir0500/aegis/actions/runs/49739080711), the harness waits up to 360 seconds for boot. It runs ordinary XCTest first on a freshly started hosted device. The simulator appearance service gets up to three attempts on timeouts or recognized transient errors with one and two seconds of backoff. A command may take at most 60 seconds within its 150-second phase. Readiness, XCTest exit and restoration must be recorded. Tests and assertions are never retried by this logic. Only a hosted device started for the job is shut down.

The workflow uploads failed result bundles under `xcresult-SHA-ATTEMPT-SEGMENT` when Xcode produced them. Open the downloaded `.xcresult` in Xcode. These diagnostics expire after seven days. The ordinary logs and images remain a separate, smaller artifact. A simulator error before an XCTest launch can have no bundle. The earlier run retained none.

## What ran

[Run 49335078855](https://github.com/Vlastimir0500/aegis/actions/runs/49335078855) and [Intel run 49344464024](https://github.com/Vlastimir0500/aegis/actions/runs/49344464024) each failed before the first step. [Linux 49346801919](https://github.com/Vlastimir0500/aegis/actions/runs/49346801919) passed on 51f7f5e, including a release benchmark replay.

[Apple run 49346793656](https://github.com/Vlastimir0500/aegis/actions/runs/49346793656) reached Xcode 27.2 on macOS 27.0.1. Its sole selected test was the independent path through Asha’s story.

| Target | Diagnostic result at 51f7f5e |
|---|---|
| Mac | Failed at the additional 3-of-3 count assertion. The headline check had succeeded. The log did not record the actual count label |
| iOS build | Passed build-for-testing |
| iPhone 17, iOS 27.2 | Passed one test in 260.525 s. The interval from the story tap to the next attachment was about 160 s |
| iPad Air 11-inch M4, iOS 27.2 | Failed after 446.552 s. An idle notification was missing after entering the story, then a snapshot request timed out |
| Full accessibility and Apple engine suites | Outside this diagnostic scope |

The timing reflects a loaded simulator and automation. It cannot establish a three-minute experience. Follow-up code defers speech initialization and initial cue work, exposes the count explicitly, captures the finale before asserting, records label and value, verifies the story becomes interactive and releases idle CI simulators between families. A [later Linux run](https://github.com/Vlastimir0500/aegis/actions/runs/49439965589) passed on b6e95d7.

[Apple run 49440641797](https://github.com/Vlastimir0500/aegis/actions/runs/49440641797) on 1733fcd reached Xcode 27.2. All 102 engine tests, nine Mac interactions and the iOS build succeeded. A missing Home description failed the Mac audit. Four iPhone methods failed and a fifth was interrupted. iPad did not start. The cancelled run yielded 27 Mac JPEGs but no complete record. See [accessibility findings](ACCESSIBILITY_REPORT.md). No passing native evidence from that revision can certify later changes.

## Packaging

After the local corpus replay, push the verified commit to `dev`. Run `python tools/ci.py --branch dev --qualify` with GitHub CLI signed in. It watches the push run, checks the actual jobs and archive against GitHub and dispatches a fresh full run on that same revision only after a successful first qualification or a confirmed runner shortage. Resume with the same command. Failed checks stop the process. A diagnostic subset or a rerun cannot count as a full qualification.

The two latest full runs for this SHA must be consecutive, successful, independent and non-overlapping. The controller checks complete jobs, test and audit logs, image evidence, check-run IDs and GitHub archive digests for both. Online validation requires unexpired artifacts and the same published branch tip. To recheck an existing pair explicitly, run `python tools/package.py --portable build/portable --native FIRST_DIRECTORY --confirm SECOND_DIRECTORY`. The packager checks Git membership, CRC, embedded revision and size before atomically replacing the output. A rejection leaves an older archive untouched.

The release requires the local historical replay. Before publishing the archive, the packager checks each stored byte against the Git object for its path. Independently repeat the content check with `python tools/verify_archive.py "AEGIS Submission.zip"`. The command also verifies the revision comment and file set. Its SHA-256 identifies those bytes only. For manual inspection, extract the ZIP into an empty folder, open the Xcode project, rerun the demo offline and verify Dynamic Type, VoiceOver, motion, contrast and timing on real hardware. No technical gate grants competition eligibility.
