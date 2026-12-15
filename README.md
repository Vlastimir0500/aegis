# AEGIS
**Rehearse an everyday phone task. Let the help step back as you learn.**

Asha, a retired teacher, has received a delivery-fee request. Help her check it on four different fictional phones. The engine responds to actual choices, pauses and requests for help. Afterward, try sending money, checking a message, calling family, paying a bill or navigating a new screen. No real payments, messages or accounts are involved.

AEGIS is a research prototype. The learning results come from simulation. No older-adult study has been conducted. The project records substantial AI authorship and should **not be submitted as student-authored work**. Read [AI contributions](docs/AI_USE.md) and [the 2027 requirements](docs/SUBMISSION_GUIDE.md).

## Build the app

1. On an Apple silicon Mac with Xcode 27, open `AEGIS.xcodeproj`. The root Swift package provides the portable engine and benchmarks only.
2. Select the shared AEGIS scheme and an installed iPhone, iPad or Mac destination. Minimum OS versions are iOS 18, iPadOS 18 and macOS 15. For a physical device configure the team under Signing & Capabilities.
3. Press Run. Open **Asha’s message**. Try **Let me try first**, then repeat using **Show me first**. The story is separate from saved practice. The [demo guide](docs/SUBMISSION_GUIDE.md) gives a timed path to try offline.

## Verify

Run `python tools/local.py` from a checkout with Python 3.10+ and Swift 6.4.3. Use `python3` on hosts where needed. This checks the project, assets, static accessibility and offline contracts, tooling tests, syntax in both Apple branches, strict Swift compilation, all engine tests, a release build, the design planner run and a fresh seeded benchmark replay. See the [verification guide](docs/VERIFICATION.md) for Windows, WSL, CI and release instructions.

On a Mac, run `bash tools/verify.sh` to build and test the three native targets. **Apple verification remains incomplete.** The first targeted run on 51f7f5e passed on iPhone and failed on Mac and iPad. It used one test per device. Later changes need a new full run. No screenshots or records from another revision qualify for packaging.

## Evidence and limitations

- [Architecture](docs/ARCHITECTURE.md), [mathematical foundations](docs/MATHEMATICAL_FOUNDATIONS.md), [research audit](docs/RESEARCH_AUDIT.md)
- [Benchmarks and tradeoffs](docs/BENCHMARKS.md), [machine-readable reference](docs/results/benchmark.json)
- [Accessibility](docs/ACCESSIBILITY_REPORT.md), [privacy](docs/PRIVACY_REPORT.md), [third-party credits](docs/THIRD_PARTY_CREDITS.md)
- [Native infrastructure and costs](docs/NATIVE_OPTIONS.md), [build history and release gates](docs/VERIFICATION.md)
