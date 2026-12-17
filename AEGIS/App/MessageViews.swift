import NaturalLanguage
import PhotosUI
import SwiftUI
import Vision

struct CueList: View {
    var cues: [Cue]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(cues) { cue in
                Card {
                    Text(cue.kind.title).font(.title3.weight(.semibold))
                    Text(verbatim: "“\(cue.quote)”").font(.body).foregroundStyle(Color.ink)
                    Text(cue.kind.explanation).font(.body)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Looks at a message the person chooses to bring in. Nothing is stored, and
/// no link in it is ever opened.
struct MessageCheckView: View {
    let practice: (ScenarioID) -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @State private var passage = CGRect.null
    @State private var cueInstruction = CGRect.null
    @State private var topInset: CGFloat = 0
    @Environment(\.horizontalSizeClass) private var horizontalClass
    private var stackSources: Bool { horizontalClass == .compact || typeSize >= .xLarge }
    #else
    private var stackSources: Bool { typeSize >= .xLarge }
    #endif
    @AccessibilityFocusState private var editorFocused: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @State private var showExamples = false
    @State private var text = ""
    @State private var picked: PhotosPickerItem?
    @State private var isReading = false
    @State private var problem: String?
    @State private var assessment: MessageAssessment?
    @State private var selected: CueKind?
    @State private var mayNotBeEnglish = false
    @State private var voice = Voice()
    @FocusState private var isTyping: Bool

    var body: some View {
        ScrollViewReader { proxy in
            page
                .onChange(of: assessment) { _, found in
                    if found == nil {
                        proxy.scrollTo("messageEntry", anchor: .top)
                        editorFocused = true
                    } else if !voiceOver {
                        withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo("messageResult", anchor: .top) }
                    }
                }
                .onChange(of: selected) { _, kind in
                    guard kind != nil, !voiceOver else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo("markedMessage", anchor: .top) }
                }
                .onChange(of: problem) { _, message in
                    guard let message else { return }
                    proxy.scrollTo("messageProblem")
                    AccessibilityNotification.Announcement(message).post()
                }
        }
        .navigationTitle("Check a message")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // Separate the compact result's scroll surface from the opaque bar.
        // This also protects headings at the end, where no snap is possible.
        .padding(.top, horizontalClass == .compact && assessment != nil ? 8 : 0)
        .background(Color.paper)
        #endif
        .onChange(of: voiceOver) { _, enabled in if enabled { voice.stop() } }
        .onChange(of: phase) { _, state in if state != .active { voice.stop() } }
        .onChange(of: text) {
            voice.stop()
            showExamples = false
            assessment = nil
            selected = nil
            problem = nil
        }
        .task(id: picked) {
            if let picked { await read(picked) }
        }
        .onDisappear { clear() }
    }

    private var page: some View {
        Page(area: assessment == nil ? "entry" : "result") {
            if let assessment {
                VStack(alignment: .leading, spacing: 20) {
                    result(assessment)
                    Button("Edit this message") {
                        voice.stop()
                        selected = nil
                        self.assessment = nil
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("editMessage")
                    clearButton
                }
                .id("messageResult")
            } else {
                editor.id("messageEntry")
            }
        }
        #if os(iOS)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentInsets.top
        } action: { _, inset in
            topInset = inset
        }
        .scrollTargetBehavior(ReadingPosition(passage: assessment == nil ? .null : passage,
                                              cueInstruction: horizontalClass == .compact ? cueInstruction : .null,
                                              topInset: topInset))
        #endif
    }

    #if os(iOS)
    private struct ReadingPosition: ScrollTargetBehavior {
        let passage: CGRect
        let cueInstruction: CGRect
        let topInset: CGFloat

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.y = MessageViewport.restingTop(
                proposed: target.rect.minY, original: context.originalTarget.rect.minY,
                passage: passage, height: context.containerSize.height,
                contentHeight: context.contentSize.height,
                cueInstruction: cueInstruction, topInset: topInset)
        }
    }
    #endif

    private var clearButton: some View {
        Button("Clear this message", action: clear)
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("clearMessage")
    }

    // Keep the secure system paste control and the keyboard out of the
    // results page. Editing brings the original local draft back.
    private var editor: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Let’s look at it together").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("AEGIS checks the words on this device. It never opens the links and clears its copy when you leave. Leave out passwords and codes.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            VStack(spacing: 12) {
                TextField("Type or paste the message here", text: $text, axis: .vertical)
                    .font(.title3)
                    .lineLimit(4...12)
                    .autocorrectionDisabled()
                    .focused($isTyping)
                    .padding(16)
                    .background(Color.card, in: .rect(cornerRadius: 18))
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(isTyping ? Color.aegis : Color.line, lineWidth: isTyping ? 2.5 : 1) }
                    .accessibilityFocused($editorFocused)
                    .accessibilityLabel("Message to check")
                    .accessibilityIdentifier("messageText")
                let sources = stackSources ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                sources {
                    PasteButton(payloadType: String.self) { strings in
                        let pasted = strings.joined(separator: "\n")
                        Task { @MainActor in text = pasted }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.roundedRectangle(radius: 18))
                    .controlSize(.large)
                    .tint(.aegis)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .accessibilityLabel("Paste a copied message")
                    .accessibilityHint("Available when you have copied text")
                    .accessibilityIdentifier("pasteMessage")
                    // The label closure is Sendable, so it captures the value, not the view.
                    PhotosPicker(selection: $picked, matching: .screenshots) { [isReading] in
                        Label(isReading ? "Reading…" : "Choose a screenshot", systemImage: "photo")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(isReading ? "Reading the screenshot" : "Choose a screenshot")
                    .accessibilityIdentifier("chooseScreenshot")
                    .disabled(isReading)
                }
            }
            if text.isEmpty && !isReading { examples }
            if let problem {
                Text(problem).font(.body).accessibilityIdentifier("messageProblem").id("messageProblem")
            }
            Button(action: look) { Label("Show me what to notice", systemImage: "text.magnifyingglass") }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("look")
            if !text.isEmpty || isReading { clearButton }
        }
    }

    /// Examples stay local and never replace an existing draft.
    private var examples: some View {
        let choices = [
            ("m05", "A parcel fee"), ("m01", "A new phone number"),
            ("m02", "A locked account"), ("m07", "A call from support"), ("m09", "A friend running late")
        ]
        return VStack(spacing: 12) {
            Button(showExamples ? "Hide examples" : "Try an example") { showExamples.toggle() }
                .accessibilityIdentifier("showExamples")
            if showExamples {
                ForEach(choices, id: \.0) { id, title in
                    if let sample = ScenarioLibrary.messages.first(where: { $0.id == id }) {
                        Button(title) {
                            isTyping = false
                            text = sample.text
                        }
                        .accessibilityIdentifier("example-\(id)")
                    }
                }
            }
        }
        .buttonStyle(QuietButtonStyle())
    }

    @ViewBuilder private func result(_ a: MessageAssessment) -> some View {
        ConcernHeader(concern: a.concern)
        if let note = a.coverageNote {
            Text(note).font(.body).accessibilityIdentifier("partialMessage")
        }
        if mayNotBeEnglish {
            Text("AEGIS knows English wording best, so it may miss things in this message.").font(.body)
        }
        NavigationLink(value: Destination.recovery) {
            Label("I already replied, tapped or paid", systemImage: "lifepreserver")
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityIdentifier("openRecovery")
        Button {
            if voiceOver {
                AccessibilityNotification.Announcement(a.spokenSummary).post()
            } else {
                voice.say(a.spokenSummary, rate: app.preferences.speechRate)
            }
        } label: { Label("Read the guidance aloud", systemImage: "speaker.wave.2") }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("readResult")
        if !a.cues.isEmpty || !a.links.isEmpty {
            MarkedMessage(assessment: a, selected: selected)
                #if os(iOS)
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named("aegisPageContent"))
                } action: { frame in
                    passage = frame
                }
                .onDisappear { passage = .null }
                #endif
                .id("markedMessage")
        }
        if !a.cues.isEmpty {
            Text("Things to notice").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("Tap a sign to mark its words in the message.").font(.body).foregroundStyle(Color.quietInk)
                #if os(iOS)
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named("aegisPageContent"))
                } action: { frame in
                    cueInstruction = frame
                }
                .onDisappear { cueInstruction = .null }
                #endif
            SignCards(cues: a.cues, selected: $selected)
        }
        if !a.links.isEmpty {
            LinkBreakdown(links: a.links)
        }
        Card {
            Text("A way to check").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("Leave the message alone for a moment. Open the organization’s own app, or call the number printed on your card or bill.").font(.body)
        }
        TrustedButtons()
        let scenario = CueDetector.practice(for: a.cues)
        Button("Practice this: \(scenario.title.lowercased())") { practice(scenario) }
            .buttonStyle(MainButtonStyle())
            .accessibilityIdentifier("practiceMessage")
    }

    private func clear() {
        picked = nil
        text = ""
        problem = nil
        assessment = nil
        selected = nil
        voice.stop()
        isReading = false
        mayNotBeEnglish = false
        isTyping = false
    }

    private func look() {
        isTyping = false
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            problem = "Paste or type the message first."
            return
        }
        // A late OCR response must never replace a message being reviewed.
        picked = nil
        isReading = false
        problem = nil
        let result = MessageChecker().assess(text)
        let language = NLLanguageRecognizer()
        language.processString(result.text)
        let english = language.languageHypotheses(withMaximum: 3)[.english] ?? 0
        mayNotBeEnglish = result.text.count > 20 && english < 0.5
        selected = nil
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2)) {
            assessment = result
        }
    }

    private func read(_ item: PhotosPickerItem) async {
        let original = text
        isReading = true
        problem = nil
        defer {
            if picked == item { isReading = false; picked = nil }
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
            try Task.checkCancellation()
            let found = try await Self.recognize(data)
            guard !Task.isCancelled, picked == item else { return }
            if text != original {
                problem = "You edited the message while the picture was being read. Your words have been kept."
            } else if found.isEmpty {
                problem = "No words were found in that picture. You can type the message instead."
            } else {
                text = found
            }
        } catch {
            guard !Task.isCancelled, picked == item else { return }
            problem = "That picture could not be read. You can type the message instead."
        }
    }

    /// On-device text recognition.
    nonisolated private static func recognize(_ image: Data) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let lines = try await request.perform(on: image)
        return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

/// Eight short messages, half ordinary. Learning to leave ordinary messages
/// alone matters as much as noticing the others.
struct DrillView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var messages: [ScamMessage] = []
    @State private var index = 0
    @State private var answer: Bool?
    @State private var agreed = 0
    @AccessibilityFocusState private var feedbackIsFocused: Bool

    private let detector = CueDetector()

    var body: some View {
        Page(area: "drill") {
            if index < messages.count {
                question(messages[index])
            } else if !messages.isEmpty {
                let report = "You read \(messages.count) messages."
                Text(verbatim: report).font(.largeTitle.bold())
                    .accessibilityLabel(Text(verbatim: report))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("drillSummary")
                Text(agreed == messages.count ? "Every choice fit the message." : "\(agreed) choices fit the message. The others are worth another look another day.")
                    .font(.title3)
                Text("When a message asks you to act, pause and check by a route you choose.")
                    .font(.title3)
                Button("Done") { dismiss() }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("drillDone")
            }
        }
        .id(index)
        .onChange(of: answer) { _, value in feedbackIsFocused = value != nil }
        .navigationTitle("Reading messages")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            if messages.isEmpty { messages = ScenarioLibrary.drill(count: 8, seed: .random(in: 0 ... .max)) }
        }
    }

    @ViewBuilder private func question(_ m: ScamMessage) -> some View {
        Text("Message \(index + 1) of \(messages.count)").font(.body).foregroundStyle(Color.quietInk)
            .accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: 6) {
            Text(m.sender).font(.headline).foregroundStyle(Color.quietInk)
            Text(m.text).font(.title2).padding(18).background(Color.card, in: .rect(cornerRadius: 20))
        }
        .accessibilityElement(children: .combine)
        if let answer {
            let cues = detector.cues(in: m.text)
            Text(answer == m.deservesCheck ? "That fits." : m.deservesCheck ? "This one deserves a check." : "It’s fine to check if you’re unsure.")
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("drillFeedback")
                .accessibilityFocused($feedbackIsFocused)
            if cues.isEmpty {
                Text("AEGIS found no familiar pressure cues. That alone cannot tell you who sent the message.").font(.title3)
            } else {
                CueList(cues: cues)
            }
            Button("Next") { self.answer = nil; index += 1 }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("drillNext")
        } else {
            Text("What would you do?").font(.title3.weight(.semibold))
            VStack(spacing: 12) {
                Button("Check it my own way first") { choose(true, m) }.accessibilityIdentifier("drillCheck")
                Button("Nothing to check here") { choose(false, m) }.accessibilityIdentifier("drillLeave")
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    private func choose(_ check: Bool, _ m: ScamMessage) {
        answer = check
        if check == m.deservesCheck { agreed += 1 }
        var l = app.learner
        l.detection.record(deservedCheck: m.deservesCheck, choseToCheck: check)
        app.keep(l)
    }
}
