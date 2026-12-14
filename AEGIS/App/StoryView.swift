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

    private let cues = CueDetector().cues(in: Story.message.text)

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
        Page {
            Text("Asha is 71. She taught chemistry for thirty years.").font(.largeTitle.bold())
            Text("When a message like this arrives, she sends it to her grandson and waits for him to tell her what to do. She would rather not have to ask.")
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
        Page {
            Text("Things to notice").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            CueList(cues: cues)
            Text("AEGIS cannot know who sent this. Asha can find out, by checking in a way she chooses.")
                .font(.title3)
            Text("Take her place. How would you like to begin?").font(.title3.weight(.semibold))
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

    /// What the engine would plan now for the next phone.
    private func between(_ run: Int) -> some View {
        let last = learner.records.last
        let alone = last?.stepsAlone ?? 0, total = last?.steps.count ?? 0
        return Page {
            Text(alone == total ? "You did that on your own." : alone == 0 ? "You found the way." : "\(alone) of \(total) steps were all yours.")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Here is a phone you have not seen. Different company, different words, different places. The same idea still works.")
                .font(.title3)
            HelpTrail(runs: trail)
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
        return Page {
            Text(quiet ? "That phone was new to you, and you needed nothing from me."
                 : finished ? "Help stayed close, because it was still useful. It will step back when you are ready."
                 : "The best help is the help you no longer need.")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("finale")
            if !trail.isEmpty { HelpTrail(runs: trail) }
            if !learner.records.isEmpty {
                IndexCard(summary: learner.independence())
            }
            Card {
                Text("What just happened").font(.headline)
                Text("AEGIS estimated, for each skill, whether you knew this screen or understood the idea. Only a screen you had never seen can tell the two apart, so every phone was different.")
                Text("It never counted slowness against you, and asking for help was not a mistake.")
                Text("Everything ran on this device.")
            }
            .font(.body)
            Text("Next time, Asha checks for herself.").font(.title2.weight(.semibold))
            Button("Finish") { dismiss() }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("finishStory")
        }
    }
}

/// Planned help on each phone, emptying from left to right.
struct HelpTrail: View {
    var runs: [[AssistanceLevel]]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        Card {
            Text("Help planned for each step").font(.headline)
            layout {
                ForEach(Array(runs.enumerated()), id: \.offset) { i, levels in
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Phone \(i + 1)").font(.subheadline).foregroundStyle(Color.quietInk)
                        ForEach(Array(levels.enumerated()), id: \.offset) { _, level in HelpMarks(level: level, size: 14) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Phone \(i + 1)")
                    .accessibilityValue(levels.map(\.shortName).joined(separator: ", "))
                }
            }
        }
    }
}
