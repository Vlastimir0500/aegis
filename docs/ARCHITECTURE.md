# Architecture

```
AEGIS/
  Core/   the engine: plain Swift, no UI, no Apple-only frameworks
  App/    SwiftUI, speech, storage, Vision, App Intents
AEGISUITests/          drives the real app
Tests/, Benchmarks/    engine tests and simulations (Package.swift)
tools/                 project generator, contrast check, table writer
```

The app target compiles `Core` directly. `Package.swift` exists only so that the engine can be tested and benchmarked from the command line, on Mac, Linux or Windows. There are no third-party dependencies.

## Why the split

Everything that decides something is in `Core`, as value types with time and randomness passed in. So every decision can be replayed exactly, and the tests and the benchmark run the same code as the app. Views only show state and report taps.

## One rehearsal

```
tap ─► RehearsalView ─► RehearsalModel ─► RehearsalSession.choose(id, now)
                            │                  │ records Evidence
                            │                  ├─► SkillBelief        what do they know?
                            │                  ├─► ScaffoldingPolicy  how much help next?
                            │                  └─► PaceModel          how long should help wait?
        5 ticks a second ───┘                         │
                            ◄── AssistancePlan ───────┘
speech, highlight, demonstration
```

| File | Job |
|---|---|
| `SkillBelief` | Three-state belief, parameter mixture, forgetting |
| `ScaffoldingPolicy` | Help level and its timing |
| `MotorModel` | Touch spread and bias, size suggestion |
| `IndependenceIndex` | Scoring of finished attempts |
| `Variation` | Layout, wording, order, and brand changes |
| `ScenarioLibrary` | All fictional content |
| `ScamAwareness` | Bounded text normalization, ten cue categories, drill metrics and rehearsal suggestions |
| `LinkInspector` | Inert text analysis of up to eight distinct addresses using a limited set of suffixes and organization names |
| `MessageCheck` | Combines cue weights with the strongest address finding, reports coverage limits and prepares speech without message text |
| `Recovery` | Eight recovery paths, plain-language actions and validation for trusted numbers |
| `RehearsalSession` | State machine joining the above |
| `Story` | Which four phones the introduction shows. No results |

## Explaining decisions

`RehearsalSession.helpChanges` records every net change in help, with a plain reason. The summary page shows them under "What I changed, and why". They come from the decision itself, not from a second model of it, and a test checks that each change is explained once and that nothing else is.

## Suggesting practice

`Learner.suggestion` is the rehearsal left longest. A model-based planner was tested and rejected (`BENCHMARKS.md`).

## Adding a skill

Add a `SkillID` and a function in `ScenarioLibrary` that returns steps. Belief, help, variation, the practice phone, and accessibility all work from the step data. `ContentTests` then checks every one of the 81 variations.

## Decisions

- **The practice phone never hints.** All its buttons look equal. Only AEGIS's own help points, and it is drawn separately, so that people learn the phone and not AEGIS.
- **The clock stops** while AEGIS speaks or the app is in the background.
- **One voice.** With VoiceOver on, AEGIS posts announcements and does not speak over it.
- **The introduction uses a separate learner** in memory, so a demonstration never changes someone's own record.
- **SwiftData stores one record** with two encoded values. The learner is always read and written whole, so a relational schema would add migration risk without benefit.
- **No Foundation Models and no Share extension.** See `RESEARCH_AUDIT.md`, section 4.

## Apple technologies

| Used for | Framework |
|---|---|
| Interface, all three platforms | SwiftUI |
| Storage | SwiftData |
| Spoken guidance, on-device voices | AVFoundation |
| Reading a chosen screenshot | Vision, PhotosUI |
| Noticing that a message is not in English | NaturalLanguage |
| "Practice Send money with AEGIS" | App Intents |
| Gentle confirmation | SwiftUI sensory feedback, which plays Core Haptics patterns where the hardware has them |

## Storage and time boundaries

A plan reads a time-adjusted copy of each belief. Only an observed response consumes the gap since practice. Opening and leaving a rehearsal cannot advance the stored observation date. The session records the help that actually arrived before the action. The story keeps its own learner and the final screen reports the last phone’s actual unaided count separately from the planned levels.

The model opens SwiftData with CloudKit disabled. It decodes both stored values before publishing either and blocks replacement writes after a read failure. Erasure resets memory after the store has saved. Other windows invalidate stale saves. Optional speech is initialized when requested. Message text and recognition state belong to the message view. See [privacy](PRIVACY_REPORT.md) for boundaries and open device checks.

## Verification boundaries

The portable library shares the app’s Core files. Windows can compile them directly with Swift Testing and the Swift toolchain’s MSVC support. SwiftPM is the Linux path. These builds never link SwiftUI. Only Xcode compiles the application, executes XCTest and captures the device screenshots. See [verification](VERIFICATION.md) for the evidence contract.

## Protection flow

Home leads to the checker, recovery steps and saved people. The checker can read a local example, an explicit paste or a user-selected screenshot. Local Vision recognition is cancellable and cannot replace an intervening edit. The summary uses the same assessment as the signs and address breakdown. All text is inert. A rehearsal receives a scenario identifier only. Messages and concern levels do not affect mastery.

A separately saved number is rechecked against the trusted list on the review screen. A system link is created only for the numeric call or text destination. Cancel returns without any system handoff. See the privacy report for OS storage and backup boundaries.

The optional browser demonstration lives in `tools/preview`. Its generated lists and instructions follow the Swift sources. JavaScript regular expressions and its 5,000 UTF-16-unit limit can behave differently from Swift Unicode matching. The preview does not run Vision or the adaptive Swift engine.

## Verification boundary

On iOS, Page selects iPhonePage or iPadPage from the device family. Each owns its scroll view, keyboard dismissal, margins and width. Both use one opaque surface, so panels are outlined instead of filled, and content runs to the bottom of the window. Scrolling is never snapped. A narrow iPad window still uses the tablet layout. Rehearsals use the same surface on their own scrolling panes. Only the background extends outside the safe area. The Mac retains its AppKit window geometry and SwiftUI scroll treatment.

During UI tests each scroll view publishes its offset and range in an automation identifier. XCTest takes snapshots of actual scroll and navigation frames, uses real gestures and runs the full accessibility audit. The development host can exercise the geometry calculations. Message entry, analysis and editing share one local draft. A result removes the composer from the layout. Edit returns to the draft and clearing or leaving discards it. The checker cancels pending image recognition when analysis starts.

The workflow partitions named tests into focused, interaction and accessibility groups. The final record retains the unmodified native logs, per-job manifests and screenshot hashes. Individual device results cannot stand in for other devices or be mixed across attempts. The release ZIP is assembled from the verified Git revision and compared against its original blobs.
