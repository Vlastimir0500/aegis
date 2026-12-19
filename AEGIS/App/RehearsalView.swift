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
    @AccessibilityFocusState private var feedbackIsFocused: Bool

    init(model: RehearsalModel, leaveTitle: String = "Stop for now", leave: @escaping (RehearsalModel) -> Void = { $0.stop() },
         finished: @escaping (RehearsalSession) -> Void) {
        _model = State(initialValue: model)
        self.leaveTitle = leaveTitle
        self.leave = leave
        self.finished = finished
    }

    var body: some View {
        GeometryReader { space in
            #if os(iOS)
            let sideBySide = !MobileFamily.isPhone && space.size.width >= 760 && !typeSize.isAccessibilitySize
            #else
            let sideBySide = space.size.width >= 760 && !typeSize.isAccessibilitySize
            #endif
            let needsOneScroll = typeSize >= .xxLarge || space.size.height < 700
            // Keep Stop (or Skip) still when a hint arrives or the phone scrolls.
            // Short windows need room for a wrapped label and usable scroll area.
            let pinLeave = space.size.height >= (typeSize.isAccessibilitySize ? 480 : 300)
            Group {
                if sideBySide {
                    HStack(alignment: .top, spacing: 32) {
                        VStack(spacing: 16) {
                            ScrollView {
                                VStack(spacing: 16) {
                                    guide
                                    if !pinLeave { leaveButton }
                                }
                            }
                            .accessibilityLabel("Practice guidance")
                            .solidEdges("guide")
                            .id(model.session.stepIndex)
                            if pinLeave { leaveButton }
                        }
                        .frame(maxWidth: 400)
                        phoneScroll.frame(maxWidth: 440)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                } else if needsOneScroll {
                    // Let the guide and phone scroll together at large sizes.
                    VStack(spacing: 8) {
                        combinedScroll(includesLeave: !pinLeave)
                        if pinLeave {
                            leaveButton.padding(.horizontal, 16).padding(.bottom, 8)
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        guide
                        phoneScroll
                        leaveButton
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink)
        .sensoryFeedback(.success, trigger: model.confirmations)
        .sensoryFeedback(.impact(weight: .light), trigger: model.corrections)
        .task {
            model.isActive = scenePhase == .active
            model.voiceOverIsRunning = voiceOver
            await model.run()
        }
        .onChange(of: voiceOver) { _, on in model.voiceOverIsRunning = on }
        .onChange(of: scenePhase) { _, phase in model.isActive = phase == .active }
        .onChange(of: model.session.stepIndex) { goalIsFocused = true }
        .onChange(of: model.corrections) {
            if voiceOver { feedbackIsFocused = true }
        }
        .onChange(of: model.session.isFinished) { _, done in if done { finished(model.session) } }
    }

    private var phone: some View {
        PracticePhone(model: model)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.session.stepIndex)
    }

    private var leaveButton: some View {
        Button(leaveTitle) { leave(model) }
            .buttonStyle(QuietButtonStyle())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("leave")
    }

    private var phoneScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                phone.id("phoneTop").padding(.horizontal, 4).padding(.bottom, 22)
            }
            .accessibilityLabel("Practice phone")
            .scrollBounceBehavior(.basedOnSize)
            .solidEdges("phone")
            .onChange(of: model.session.stepIndex) { scroll(proxy, to: "phoneTop", anchor: .top) }
            .onChange(of: model.helpTarget) { _, id in scroll(proxy, to: id, anchor: .center) }
        }
    }

    private func combinedScroll(includesLeave: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    guide.id("guide")
                    phone
                    if includesLeave { leaveButton }
                }
                .padding(16)
            }
            .accessibilityLabel("Practice guidance and phone")
            .solidEdges("combined")
            #if os(iOS)
            .topRule()
            .padding(.top, 8)
            #endif
            .onChange(of: model.session.stepIndex) { scroll(proxy, to: "guide", anchor: .top) }
            .onChange(of: model.corrections) { scroll(proxy, to: "feedback", anchor: .top) }
            .onChange(of: model.helpTarget) { _, id in
                if model.note == nil { scroll(proxy, to: id, anchor: .center) }
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String?, anchor: UnitPoint? = nil) {
        // VoiceOver follows focus. Do not move the page underneath it.
        guard !voiceOver, let id else { return }
        withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo(id, anchor: anchor) }
    }

    private var status: some View {
        let delivered = model.session.delivered
        let level = delivered == .independent ? model.session.plan.level : delivered
        return HStack(alignment: .firstTextBaseline) {
            HelpMarks(level: level).accessibilityHidden(true)
            Text(delivered == .independent ? level.promise : level.inUse)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("assistanceStatus")
        }
        .font(.subheadline)
        .foregroundStyle(Color.quietInk)
    }

    private var count: some View {
        let number = model.session.stepIndex + 1, total = model.session.rehearsal.steps.count
        return Text(verbatim: "Step \(number) of \(total)")
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The guide wraps independently of the phone and the exit control.
    private var guide: some View {
        VStack(alignment: .leading, spacing: 8) {
            // One row when it fits, two when the text is larger.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    status.fixedSize()
                    Spacer(minLength: 12)
                    count.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) { status; count }
            }
            Text(model.step.goal)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($goalIsFocused)
                .accessibilityIdentifier("goal")
            if let note = model.note {
                Label(note, systemImage: "arrow.uturn.backward")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note)
                    .accessibilityFocused($feedbackIsFocused)
                    .accessibilityIdentifier("note")
                    .id("feedback")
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
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button("Help me", action: model.askForHelp).accessibilityIdentifier("help")
                Button("Say it again", action: model.repeatGoal).accessibilityIdentifier("repeat")
            }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(14)
        .panel(.card, radius: 22)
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
    @State private var erasureID: UUID?

    var body: some View {
        Group {
            if let result {
                SummaryView(session: result, again: { self.result = nil; self.model = nil }, done: { dismiss() })
            } else if let model {
                RehearsalView(model: model) { session in
                    guard erasureID == app.erasureID else { return }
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
            // A different window may have erased all practice while this
            // rehearsal held a copy. Never write the old history back.
            if let model, result == nil, erasureID == app.erasureID, !model.session.records.isEmpty {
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
        return Page(area: "intro") {
            Image(systemName: scenario.symbol).font(.system(size: 52)).foregroundStyle(Color.aegis).accessibilityHidden(true)
            Text(rehearsal.introduction).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("This is a practice phone. No money moves and no messages are sent. You can stop or ask for help at any step.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            if !practiced.isEmpty, !practiced.contains(variation) {
                Label("This one will look different from before. The steps you know still work.", systemImage: "sparkle.magnifyingglass")
                    .font(.title3)
            }
            Button("Begin") {
                erasureID = app.erasureID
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
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: RehearsalSession
    let again: () -> Void
    let done: () -> Void

    private var alone: Int { session.learner.records.last?.stepsAlone ?? 0 }

    private var headline: String {
        let total = session.rehearsal.steps.count
        if session.outcome == .stopped { return "Stopping is fine. It will be here when you want it." }
        if alone == total { return "You did every step on your own." }
        if alone == 0 {
            if session.records.contains(where: { $0.errors > 0 }) {
                return "You finished with help. You can try again whenever you like."
            }
            return "You finished. Next time, help will wait a little longer."
        }
        return "You did \(alone) of \(total) steps on your own."
    }

    var body: some View {
        Page(area: "summary") {
            Text(verbatim: headline)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("headline")
            if session.outcome == .completed {
                Text(session.rehearsal.closing).font(.title3)
            }
            if let warning = app.storageWarning { Label(warning, systemImage: "exclamationmark.circle") }
            if session.records.contains(where: \.finished) {
                Card {
                    Text("How each step went").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(Array(session.rehearsal.steps.enumerated()), id: \.offset) { i, step in
                        if i < session.records.count, session.records[i].finished {
                            let layout = typeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                            layout {
                                Text(step.skill.ability).font(.body)
                                if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
                                Text(session.records[i].help.shortName).font(.body.weight(.medium)).foregroundStyle(Color.quietInk)
                            }
                            .accessibilityElement(children: .combine)
                        }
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
                Button("Practice again", action: again).buttonStyle(MainButtonStyle()).accessibilityIdentifier("again")
                Button("Done", action: done).buttonStyle(QuietButtonStyle()).accessibilityIdentifier("done")
            }
        }
    }
}

/// A question, never an automatic change. Asked between rehearsals only, so
/// that controls never move while someone is learning them.
private struct SizeQuestion: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    let size: TargetSize

    var body: some View {
        Card {
            Text("Would larger buttons be more comfortable?").font(.title3.weight(.semibold))
            Text("Some taps landed close to the edge. You can change this at any time in Settings.").font(.body)
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button("Yes, larger") { app.preferences.targetSize = size }
                Button("Keep as is") { app.preferences.declinedSizes.insert(size) }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }
}
