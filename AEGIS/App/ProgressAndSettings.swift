import SwiftUI

/// The Independence Index as three honest arcs. An arc that has not been
/// measured stays hollow instead of showing zero or being left out.
struct IndexCard: View {
    var summary: IndependenceIndex.Summary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isDrawn = false
    @ScaledMetric(relativeTo: .title) private var diameter = 132.0

    private struct Part: Identifiable {
        var name: String, missing: String
        var share: Double, value: Double?, start: Double
        var id: String { name }
    }

    private var parts: [Part] {
        let w = IndependenceIndex.weights
        return [
            Part(name: "On a screen you know", missing: "Not measured yet", share: w.practiced, value: summary.practiced, start: 0),
            Part(name: "On a screen you had never seen", missing: "Not measured yet", share: w.unfamiliar, value: summary.unfamiliar, start: w.practiced),
            Part(name: "After a day or more away", missing: "Come back tomorrow to find out", share: w.retained, value: summary.retained, start: w.practiced + w.unfamiliar),
        ]
    }

    var body: some View {
        let layout = typeSize >= .xLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .center, spacing: 24))
        Card {
            Text("Independence").font(.headline).accessibilityAddTraits(.isHeader)
            layout {
                ring
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(parts) { p in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.body).foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(p.value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? p.missing)
                                .font(p.value == nil ? .body : .title3.weight(.semibold))
                                .foregroundStyle(p.value == nil ? Color.quietInk : Color.ink)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if summary.measurable < 1 {
                let ceiling = summary.measurable.formatted(.percent.precision(.fractionLength(0)))
                let report = "With the practice so far, the highest possible score is \(ceiling). Dashed sections are still waiting for practice."
                Text(verbatim: report)
                    .font(.body)
                    .foregroundStyle(Color.quietInk)
                    .accessibilityLabel(Text(verbatim: report))
                    .accessibilityIdentifier("measurable")
            }
        }
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 1)) { isDrawn = true } }
    }

    private var ring: some View {
        ZStack {
            ForEach(parts) { p in
                let gap = 0.012
                Circle()
                    .trim(from: p.start + gap, to: p.start + p.share - gap)
                    .stroke(Color.line, style: StrokeStyle(lineWidth: p.value == nil ? 3 : 14, lineCap: .butt, dash: p.value == nil ? [4, 5] : []))
                if let v = p.value {
                    Circle()
                        .trim(from: p.start + gap, to: p.start + gap + (p.share - 2 * gap) * (isDrawn ? v : 0))
                        .stroke(Color.aegis, style: StrokeStyle(lineWidth: 14, lineCap: .butt))
                }
            }
            .rotationEffect(.degrees(-90))
            Text(summary.index.formatted(.percent.precision(.fractionLength(0))))
                .font(.title.bold().monospacedDigit())
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: min(diameter, 260))
        .padding(7)
        .accessibilityElement()
        .accessibilityLabel("Independence")
        .accessibilityValue(summary.index.formatted(.percent.precision(.fractionLength(0))))
    }
}

struct IndependenceView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Page(area: "progress") {
            Text("My independence").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if app.learner.beliefs.isEmpty {
                Text("Choose a practice task on the home page to see which steps you can do on your own. Asha’s story stays separate.")
                    .font(.title3)
                    .accessibilityIdentifier("emptyProgress")
            } else {
                IndexCard(summary: app.learner.independence())
                Card {
                    Text("What you can do").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(SkillID.allCases.filter { app.learner.beliefs[$0] != nil }, id: \.self) { skill in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(skill.ability).font(.body.weight(.medium))
                            Text(status(skill)).font(.body).foregroundStyle(Color.quietInk)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            NavigationLink("How this is worked out", value: Destination.explanation)
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("explain")
        }
        .navigationTitle("Independence")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func status(_ skill: SkillID) -> String {
        let belief = app.learner.belief(skill)
        if belief.hasShownTransfer { return "On your own, even on a screen you had never seen" }
        return switch app.learner.policies[skill]?.practiced.level ?? .demonstration {
        case .independent: "On your own, on screens you know"
        case .spoken: "With a spoken hint nearby"
        case .highlight: "With a highlight nearby"
        case .demonstration: "Just beginning"
        }
    }
}

struct ExplanationView: View {
    var body: some View {
        Page(area: "explanation") {
            Text("How this is worked out").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Finishing a step on your own earns full credit. A hint leaves 70 percent, an outline 40 percent, and a demonstration 10 percent. Each wrong choice reduces the remaining credit by a quarter.")
            Text("Steps where the details matter most count double. These include checking an amount and choosing who to pay. Recent practice counts more than older practice.")
            Text("A task that ends with the wrong result earns nothing. One stopped part-way can earn at most half.")
            Text("Screens you know make up 45 percent, screens you had never seen 35 percent, and coming back after a day 20 percent. So nobody can reach 100 percent on the first day.")
            Text("Time is never part of it. This describes practice inside AEGIS. It is not a test of ability or health.")
        }
        .font(.title3)
        .navigationTitle("Independence")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.targetHeight) private var height
    @State private var voice = Voice()
    @State private var isConfirmingErase = false

    var body: some View {
        @Bindable var app = app
        Page(area: "settings") {
            Text("Settings").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Card {
                Toggle("Read each step aloud", isOn: $app.preferences.readsAloud).font(.title3)
                    .frame(minHeight: height)
                    .accessibilityIdentifier("readAloud")
                Choices(title: "Speaking speed", selection: $app.preferences.speechRate,
                        options: [("Slower", 0.4), ("Usual", 0.46), ("Faster", 0.52)])
                if voiceOver {
                    Text("VoiceOver reads the guidance using its own voice and speed.").font(.body)
                } else {
                    Text("“Take all the time you like.”").font(.body)
                    Button("Hear an example") { voice.say("Take all the time you like.", rate: app.preferences.speechRate) }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("voiceExample")
                }
            }
            Card {
                Choices(title: "How long help waits", selection: $app.preferences.paceMultiplier,
                        options: [("Sooner", 0.7), ("My pace", 1.0), ("Longer", 1.8)])
            }
            Card {
                Choices(title: "When something is new", selection: $app.preferences.opening,
                        options: [("Show me first", .showMeFirst), ("Let me try first", .letMeTryFirst)])
            }
            Card {
                Choices(title: "Button size", selection: $app.preferences.targetSize,
                        options: [("Standard", .standard), ("Large", .large), ("Extra large", .extraLarge)])
                Text("Text size follows your device’s own setting.").font(.body).foregroundStyle(Color.quietInk)
            }
            Card {
                Text("Your privacy").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("AEGIS stores practice, recent tap offsets, settings and any names and numbers you add. Device backups may include them. Checked messages and pictures are cleared when you leave. Calls and texts use only a number you choose.").font(.body)
                if let warning = app.storageWarning { Label(warning, systemImage: "exclamationmark.circle") }
                Button("Forget everything", role: .destructive) { isConfirmingErase = true }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("erase")
            }
            Card {
                Text("About").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("The practice stories are fictional. Checking a real message can help you spot warning signs, but cannot prove who sent it. AEGIS does not assess or treat any health condition.").font(.body)
            }
        }
        .accessibilityLabel("Practice and privacy settings")
        .navigationTitle("Settings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog("Forget all practice, settings and people you added?", isPresented: $isConfirmingErase, titleVisibility: .visible) {
            Button("Forget everything", role: .destructive) { app.eraseEverything() }
            Button("Keep", role: .cancel) {}
        }
        .onDisappear { voice.stop() }
        .onChange(of: voiceOver) { _, enabled in if enabled { voice.stop() } }
    }
}
