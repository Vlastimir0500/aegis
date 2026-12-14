# Architecture

```
AEGIS/
  Core/   the engine: plain Swift, no UI, no Apple-only frameworks
  App/    SwiftUI, speech, storage, Vision, App Intents
AEGISUITests/          drives the real app
Tests/, Benchmarks/    engine tests and simulations (Package.swift)
tools/                 project generator, contrast check, table writer
```

The app target compiles `Core` directly. `Package.swift` exists only so that the engine can be tested and benchmarked from the command line, on a Mac or on Linux. There are no third-party dependencies.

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
| `ScamAwareness` | Cue rules, practice scoring |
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
