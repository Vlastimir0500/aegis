import SwiftUI

/// One rehearsal: the practice phone, and AEGIS beside or below it. They are
/// kept visibly separate so that people learn the phone, not AEGIS.
struct RehearsalView: View {
    @State private var model: RehearsalModel
    private let leaveTitle: String
    private let leave: (RehearsalModel) -> Void
    private let finished: (RehearsalSession) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var goalIsFocused: Bool

    init(model: RehearsalModel, leaveTitle: String = "Stop for now", leave: @escaping (RehearsalModel) -> Void = { $0.stop() },
         finished: @escaping (RehearsalSession) -> Void) {
        _model = State(initialValue: model)
        self.leaveTitle = leaveTitle
        self.leave = leave
        self.finished = finished
    }

    var body: some View {
        GeometryReader { space in
            let sideBySide = space.size.width >= 760 && !typeSize.isAccessibilitySize
            Group {
                if sideBySide {
                    HStack(alignment: .top, spacing: 32) {
                        ScrollView { VStack(spacing: 16) { guide; leaveButton } }.frame(maxWidth: 400)
                        phoneScroll(withLeave: false).frame(maxWidth: 440)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                } else if typeSize.isAccessibilitySize {
                    // With very large text everything scrolls together, so that
                    // neither half is squeezed into an unreadable strip.
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 16) { guide; phone; leaveButton }.padding(16)
                        }
                        .solidEdges()
                        .onChange(of: model.helpTarget) { _, id in scroll(proxy, to: id) }
                    }
                } else {
                    VStack(spacing: 8) {
                        guide
                        phoneScroll(withLeave: true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink)
        .sensoryFeedback(.success, trigger: model.confirmations)
        .sensoryFeedback(.impact(weight: .light), trigger: model.corrections)
        .task {
            model.voiceOverIsRunning = voiceOver
            await model.run()
        }
        .onChange(of: voiceOver) { _, on in model.voiceOverIsRunning = on }
        .onChange(of: scenePhase) { _, phase in model.isActive = phase == .active }
        .onChange(of: model.session.stepIndex) { goalIsFocused = true }
        .onChange(of: model.session.isFinished) { _, done in if done { finished(model.session) } }
    }

    private var phone: some View {
        PracticePhone(model: model)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.session.stepIndex)
    }

    private var leaveButton: some View {
        Button(leaveTitle) { leave(model) }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("leave")
    }

    private func phoneScroll(withLeave: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    phone
                    if withLeave { leaveButton }
                }
                .padding(4)
            }
                .scrollBounceBehavior(.basedOnSize)
                .solidEdges()
                .onChange(of: model.helpTarget) { _, id in scroll(proxy, to: id) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String?) {
        guard let id else { return }
        withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo(id) }
    }

    private var status: some View {
        HStack(alignment: .firstTextBaseline) {
            HelpMarks(level: model.session.plan.level).accessibilityHidden(true)
            Text(model.session.plan.level.promise).fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .foregroundStyle(Color.quietInk)
    }

    private var count: some View {
        let number = model.session.stepIndex + 1, total = model.session.rehearsal.steps.count
        return Text("\(number) of \(total)")
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.quietInk)
            .accessibilityLabel("Step \(number) of \(total)")
    }

    /// Kept compact so that every choice on the practice phone is visible
    /// without scrolling on a standard iPhone at the default text size.
    private var guide: some View {
        VStack(alignment: .leading, spacing: 8) {
            // One row when it fits, two when the text is larger.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { status; Spacer(); count }
                VStack(alignment: .leading, spacing: 6) { status; count }
            }
            Text(model.step.goal)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($goalIsFocused)
                .accessibilityIdentifier("goal")
            if let note = model.note {
                Label(note, systemImage: "arrow.uturn.backward")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("note")
            } else if model.showsHint {
                Label(model.step.hint, systemImage: "quote.bubble")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hint")
            } else if model.session.isOfferingHint {
                Text("Take all the time you like. A hint is here if you want one.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button("Help me", action: model.askForHelp).accessibilityIdentifier("help")
                Button("Say it again", action: model.repeatGoal).accessibilityIdentifier("repeat")
            }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(14)
        .background(Color.card, in: .rect(cornerRadius: 22))
    }
}

/// Opens a rehearsal, then shows what happened.
struct RehearsalFlow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let scenario: ScenarioID

    @State private var voice = Voice()
    @State private var model: RehearsalModel?
    @State private var result: RehearsalSession?
    @State private var isNewLook = false

    var body: some View {
        Group {
            if let result {
                SummaryView(session: result, again: { self.result = nil; self.model = nil }, done: { dismiss() })
            } else if let model {
                RehearsalView(model: model) { session in
                    app.keep(session.learner)
                    result = session
                }
            } else {
                introduction
            }
        }
        .navigationTitle(scenario.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onDisappear {
            voice.stop()
            // Leaving with the back button keeps what was already practiced.
            if let model, result == nil, !model.session.records.isEmpty {
                model.stop()
                app.keep(model.session.learner)
            }
        }
    }

    private var next: Variation { app.learner.nextVariation(for: scenario, at: .now, seed: UInt64(app.learner.records.count)) }

    private var introduction: some View {
        let variation = next
        let rehearsal = ScenarioLibrary.make(scenario, variation)
        let practiced = app.learner.practiced[scenario] ?? []
        return Page {
            Image(systemName: scenario.symbol).font(.system(size: 52)).foregroundStyle(Color.aegis).accessibilityHidden(true)
            Text(rehearsal.introduction).font(.title2.weight(.semibold))
            Text("Everything here is pretend. No money moves, no messages are sent, and nothing you tap can cause harm.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            if !practiced.isEmpty, !practiced.contains(variation) {
                Label("This one will look different from before. The steps you know still work.", systemImage: "sparkle.magnifyingglass")
                    .font(.title3)
            }
            Button("Begin") {
                model = RehearsalModel(scenario, variation: variation, learner: app.learner, preferences: app.preferences, voice: voice)
            }
            .buttonStyle(MainButtonStyle())
            .accessibilityIdentifier("begin")
        }
    }
}

/// What the person did, in words first. Numbers stay on the progress page.
struct SummaryView: View {
    @Environment(AppModel.self) private var app
    let session: RehearsalSession
    let again: () -> Void
    let done: () -> Void

    private var alone: Int { session.learner.records.last?.stepsAlone ?? 0 }

    private var headline: String {
        let total = session.rehearsal.steps.count
        if session.outcome == .stopped { return "Stopping is fine. It will be here when you want it." }
        if alone == total { return "You did every step on your own." }
        if alone == 0 { return "You finished. Next time, help will wait a little longer." }
        return "You did \(alone) of \(total) steps on your own."
    }

    var body: some View {
        Page {
            Text(headline).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("headline")
            if session.outcome == .completed {
                Text(session.rehearsal.closing).font(.title3)
            }
            Card {
                Text("How each step went").font(.headline)
                ForEach(Array(session.rehearsal.steps.enumerated()), id: \.offset) { i, step in
                    if i < session.records.count, session.records[i].finished {
                        HStack(alignment: .firstTextBaseline) {
                            Text(step.skill.ability).font(.body)
                            Spacer(minLength: 12)
                            Text(session.records[i].help.shortName).font(.body.weight(.medium)).foregroundStyle(Color.quietInk)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if !session.helpChanges.isEmpty {
                Card {
                    Text("What I changed, and why").font(.headline).accessibilityIdentifier("changes")
                    ForEach(session.helpChanges, id: \.skill) { change in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(change.skill.ability).font(.body.weight(.medium))
                            Text(change.reason).font(.body).foregroundStyle(Color.quietInk)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if let size = app.sizeSuggestion { SizeQuestion(size: size) }
            VStack(spacing: 12) {
                Button("Practice again", action: again).buttonStyle(MainButtonStyle())
                Button("Done", action: done).buttonStyle(QuietButtonStyle()).accessibilityIdentifier("done")
            }
        }
    }
}

/// A question, never an automatic change. Asked between rehearsals only, so
/// that controls never move while someone is learning them.
private struct SizeQuestion: View {
    @Environment(AppModel.self) private var app
    let size: TargetSize

    var body: some View {
        Card {
            Text("Would larger buttons be more comfortable?").font(.title3.weight(.semibold))
            Text("Your touches spread a little wider than the buttons. You can change this at any time in Settings.").font(.body)
            HStack(spacing: 12) {
                Button("Yes, larger") { app.preferences.targetSize = size }
                Button("Keep as is") { app.preferences.declinedSizes.insert(size) }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }
}
