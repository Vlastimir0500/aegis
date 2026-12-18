# AEGIS
**Check a message before you act on it. Get help if something went wrong. Practice until you no longer need the help.**

AEGIS helps older iPhone users pause when a message asks for money, a password or an urgent reply. Try an example, paste text or choose a screenshot. The app explains warning signs and examines addresses offline. It cannot verify the sender, the owner of a site or the destination after redirects. If you already acted, choose a recovery checklist. You can also review a trusted number before opening Phone or Messages. AEGIS never forwards the checked message.

Behind the checks is a rehearsal engine. Asha, a retired teacher, has received a delivery-fee request. Help her check it on four different fictional phones while the help steps back. Five practice tasks follow: sending money, checking a message, calling family, paying a bill and navigating a new screen. No real payments, messages or accounts are involved. See [protection research and evidence](docs/PROTECTION.md).

AEGIS is a research prototype. The learning results come from simulation. No older-adult study has been conducted. The project records substantial AI authorship and should **not be submitted as student-authored work**. Read [AI contributions](docs/AI_USE.md) and [the 2027 requirements](docs/SUBMISSION_GUIDE.md).

## Build the app

1. On an Apple silicon Mac with Xcode 27, open `AEGIS.xcodeproj`. The root Swift package provides the portable engine and benchmarks only.
2. Select the shared AEGIS scheme and an installed iPhone, iPad or Mac destination. Minimum OS versions are iOS 18, iPadOS 18 and macOS 15. For a physical device configure the team under Signing & Capabilities.
3. Press Run. Tap **Check a message** and paste a text with a link, then open **Asha’s message**. Try **Let me try first**, then repeat using **Show me first**. The story is separate from saved practice. The [demo guide](docs/SUBMISSION_GUIDE.md) gives a timed path to try offline.

## Verify

Run `python tools/local.py` from a checkout with Python 3.10+ and Swift 6.4.3. Use `python3` on hosts where needed. This checks the project, assets, static accessibility and offline contracts, tooling tests, syntax in both Apple branches, strict Swift compilation, all engine tests, an optimized benchmark build, a protection fixture, the planner run and a fresh seeded benchmark replay. See the [verification guide](docs/VERIFICATION.md) for Windows, WSL, CI and release instructions.

On a Mac, run `bash tools/verify.sh` to build and test all three native targets. **Apple verification remains incomplete.** [Run 50042445967](https://github.com/Vlastimir0500/aegis/actions/runs/50042445967) passed the 128 engine tests, both focused Mac tests and portable checks. Both mobile protection and dark appearance checks failed. See the [accessibility evidence](docs/ACCESSIBILITY_REPORT.md). With a clean checkout and the [local corpus replay](docs/VERIFICATION.md), push to `dev` and run `python tools/ci.py --branch dev --qualify`. It follows the focused tests and full matrix, requests a second full run after success and requires two consecutive passes on that revision before packaging.

## Evidence and limitations

- [Protection: research, design and measured results](docs/PROTECTION.md)
- [Architecture](docs/ARCHITECTURE.md), [mathematical foundations](docs/MATHEMATICAL_FOUNDATIONS.md), [research audit](docs/RESEARCH_AUDIT.md)
- [Benchmarks and tradeoffs](docs/BENCHMARKS.md), [machine-readable reference](docs/results/benchmark.json)
- [Accessibility](docs/ACCESSIBILITY_REPORT.md), [privacy](docs/PRIVACY_REPORT.md), [third-party credits](docs/THIRD_PARTY_CREDITS.md)
- [Native infrastructure and costs](docs/NATIVE_OPTIONS.md), [build history and release gates](docs/VERIFICATION.md)
