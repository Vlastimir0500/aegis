# AEGIS

**A place to rehearse everyday phone tasks, with help that steps back as you learn.**

AEGIS is an iPhone, iPad, and Mac app for older adults. People practice sending money, checking a suspicious delivery message, joining a video call, paying a bill, and making sense of an unfamiliar screen. Everything is pretend. An engine on the device estimates what each person can do, gives the least help likely to be enough, and checks understanding on screens they have never seen.

> The best assistance is the assistance you eventually no longer need.

## Run it

Open `AEGIS.xcodeproj` in Xcode 27, choose an iPhone, iPad, or Mac, and press Run. To run on your own device, choose your team under Signing & Capabilities. There is nothing to install and no network use. It needs iOS 18, iPadOS 18, or macOS 15.

Start with **Asha's message**, which takes about three minutes.

## Check it

| What | Command |
|---|---|
| Engine tests, on Mac or Linux | `swift test` |
| Every gate, on a Mac with Xcode 27 | `bash tools/verify.sh "engine mac iphone ipad"` |
| The same on GitHub | `gh workflow run verify.yml` |
| Color contrast | `python tools/contrast.py` |
| Benchmarks | `swift run -c release aegis-bench docs/results/benchmark.json` |

The latest verified results are in `docs/results/verification.json`.

## What to know before relying on it

- **It has not been tested with older adults.** The learning results are simulations, and they depend on an assumption explained in `docs/BENCHMARKS.md`.
- **It never says whether a message is genuine.** It points out things to notice and suggests a way to check.
- **An AI tool wrote the code** from the owner's brief. See `docs/AI_USE.md`, and `docs/SUBMISSION_GUIDE.md` before entering it anywhere.

## Documents

| | |
|---|---|
| `AEGIS Final Engineering Report.pdf` | Overview with pictures |
| `docs/RESEARCH_AUDIT.md` | What held up in the original research, and what did not |
| `docs/MATHEMATICAL_FOUNDATIONS.md` | Models, derivations, limits |
| `docs/ARCHITECTURE.md` | Code structure and decisions |
| `docs/BENCHMARKS.md` | Simulation results |
| `docs/ACCESSIBILITY_REPORT.md` | Design, automated audits, what remains |
| `docs/PRIVACY_REPORT.md` | Data and risks |
| `docs/SUBMISSION_GUIDE.md` | Contest rules and how this project stands |
| `docs/THIRD_PARTY_CREDITS.md`, `docs/AI_USE.md` | Credits and authorship |
