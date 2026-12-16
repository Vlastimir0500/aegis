import SwiftUI

/// The three-minute guided experience. The words and screens are written in
/// advance. How much help appears is not: it comes from the same engine as
/// everywhere else, reacting to whoever is holding the device.
struct StoryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable { case message, cues, practice(Int), between(Int), finale }

    @State private var phase = Phase.message
    /// A fresh learner, kept apart from the person's own practice.
    @State private var learner = Learner()
    @State private var opening = Opening.letMeTryFirst
    @State private var trail: [[AssistanceLevel]] = []
    @State private var voice = Voice()
    @State private var model: RehearsalModel?

    // The fictional story message never changes. Evaluate it once, on demand.
    private static let cues = CueDetector().cues(in: Story.message.text)

    var body: some View {
        Group {
            switch phase {
            case .message: message
            case .cues: noticing
            case .practice(let run):
                if let model {
                    RehearsalView(model: model, leaveTitle: "Skip to the end", leave: { _ in skip() }) { finish($0, run: run) }.id(run)
                }
            case .between(let run): between(run)
            case .finale: finale
            }
        }
        .navigationTitle("Asha’s message")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onDisappear { voice.stop() }
    }

    private func skip() {
        voice.stop()
        phase = .finale
    }

    private var skipButton: some View {
        Button("Skip to the end", action: skip).buttonStyle(QuietButtonStyle()).accessibilityIdentifier("skip")
    }

    private var message: some View {
        Page(area: "storyMessage") {
            Text("Does Asha owe a delivery fee?")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Asha, 71, taught chemistry for thirty years. She usually asks her grandson to check messages like this. Today she wants to check for herself.")
                .font(.title3)
            VStack(alignment: .leading, spacing: 6) {
                Text(Story.message.sender).font(.headline).foregroundStyle(Color.quietInk)
                Text(Story.message.text)
                    .font(.title3)
                    .padding(16)
                    .background(Color.card, in: .rect(cornerRadius: 20))
            }
            .accessibilityElement(children: .combine)
            Button("Look at it together") { phase = .cues }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("storyLook")
            skipButton
        }
    }

    private var noticing: some View {
        Page(area: "storyCues") {
            Text("Things to notice").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            CueList(cues: Self.cues)
            Text("The message alone cannot tell Asha who sent it. She can check the fee by a route she chooses.")
                .font(.title3)
            Text("Try it on four pretend phones. You can ask for help or stop at any time.")
                .font(.title3)
            Text("How would you like to begin?").font(.title3.weight(.semibold))
            VStack(spacing: 12) {
                Button("Let me try first") { opening = .letMeTryFirst; start(0) }
                    .buttonStyle(MainButtonStyle())
                    .accessibilityIdentifier("tryFirst")
                Button("Show me first") { opening = .showMeFirst; start(0) }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("showFirst")
            }
        }
    }

    private func start(_ run: Int) {
        model = RehearsalModel(Story.scenario, variation: Story.variations[run], learner: learner,
                               preferences: app.preferences, voice: voice, opening: opening, only: Story.steps)
        phase = .practice(run)
    }

    private func finish(_ session: RehearsalSession, run: Int) {
        learner = session.learner
        trail.append(session.plannedLevels)
        phase = run + 1 < Story.variations.count ? .between(run) : .finale
    }

    /// Separate the help that was ready from the help actually used.
    private func between(_ run: Int) -> some View {
        let last = learner.records.last
        let alone = last?.stepsAlone ?? 0, total = last?.steps.count ?? 0
        return Page(area: "between") {
            Text(alone == total ? "You did that on your own." : alone == 0 ? "You found the way." : "\(alone) of \(total) steps were all yours.")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("The app says no fee is due. You opened it yourself and checked the order there.")
                .font(.title3)
            HelpTrail(runs: trail)
            Text("Next, try the same check with a different layout. The buttons will move, but the idea still works.")
                .font(.title3)
            Button("Next phone") { start(run + 1) }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("nextPhone")
            skipButton
        }
    }

    private var finale: some View {
        let finished = learner.records.count == Story.variations.count
        let last = learner.records.last
        let quiet = finished && trail.last?.allSatisfy { $0 == .independent } == true && last?.stepsAlone == last?.steps.count
        return Page(area: "finale") {
            Text(quiet ? "That phone was new to you, and you needed nothing from me."
                 : finished ? "Help stayed available. You decide when to ask for it."
                 : "The best help is the help you no longer need.")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("finale")
            if let last {
                let report = "On your last phone, you did \(last.stepsAlone) of \(last.steps.count) steps without help."
                Text(verbatim: report)
                    .font(.title3)
                    .accessibilityLabel(Text(verbatim: report))
                    .accessibilityIdentifier("storyAlone")
                HelpTrail(runs: trail)
                Text("This story keeps your practice separate. It will leave your progress page unchanged.")
                    .font(.body)
                    .foregroundStyle(Color.quietInk)
            }
            Card {
                Text("A habit to keep").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Pause. Open the company’s app yourself. Compare what it says with the message.")
                Text("You can do the same with a bill or a bank notice.")
            }
            .font(.title3)
            if !trail.isEmpty {
                Text("AEGIS adjusted help for each step on this device. A new layout gives a clue about whether the idea carries over. Your pace never counted against you.")
                    .font(.body)
            }
            Button("Finish") { dismiss() }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("finishStory")
        }
    }
}

/// Planned help on each phone, emptying from left to right.
struct HelpTrail: View {
    var runs: [[AssistanceLevel]]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        Card {
            Text("Help at the start of each step").font(.headline).accessibilityAddTraits(.isHeader)
            Text("Fewer filled dots mean less help planned. The rows show choosing a route, opening the app and checking the fee.")
                .font(.body)
                .foregroundStyle(Color.quietInk)
            layout {
                ForEach(Array(runs.enumerated()), id: \.offset) { i, levels in
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Phone \(i + 1)").font(.subheadline).foregroundStyle(Color.quietInk)
                        ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                            HelpMarks(level: level, size: 12).accessibilityHidden(true)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Phone \(i + 1)")
                    .accessibilityValue(describe(levels))
                }
            }
        }
    }

    private func describe(_ levels: [AssistanceLevel]) -> String {
        zip(["Choose a route", "Open the app", "Check the fee"], levels)
            .map { "\($0.0), \($0.1.shortName)" }
            .joined(separator: ". ")
    }
}
