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
                    Text("“\(cue.quote)”").font(.body).foregroundStyle(Color.quietInk)
                    Text(cue.kind.explanation).font(.body)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Looks at a message the person chooses to bring in. Nothing is stored.
struct MessageCheckView: View {
    let practice: (ScenarioID) -> Void

    @State private var text = ""
    @State private var picked: PhotosPickerItem?
    @State private var isReading = false
    @State private var problem: String?
    @State private var cues: [Cue]?
    @State private var mayNotBeEnglish = false
    @FocusState private var isTyping: Bool

    var body: some View {
        Page {
            Text("Let’s look at it together").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Paste the words, or choose a screenshot. It stays on this device and is forgotten when you leave.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            TextField("Type or paste the message here", text: $text, axis: .vertical)
                .font(.title3)
                .lineLimit(4...12)
                .focused($isTyping)
                .padding(16)
                .background(Color.card, in: .rect(cornerRadius: 18))
                .accessibilityIdentifier("messageText")
            // The label closure is Sendable, so it captures the value, not the view.
            PhotosPicker(selection: $picked, matching: .screenshots) { [isReading] in
                Label(isReading ? "Reading…" : "Choose a screenshot", systemImage: "photo")
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(isReading)
            if let problem { Text(problem).font(.body) }
            Button("Show me what to notice", action: look)
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("look")
            if let cues { result(cues) }
        }
        .navigationTitle("Check a message")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: text) { cues = nil }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await read(item) }
        }
    }

    @ViewBuilder private func result(_ cues: [Cue]) -> some View {
        if mayNotBeEnglish {
            Text("AEGIS knows English wording best, so it may miss things in this message.").font(.body)
        }
        if cues.isEmpty {
            Card {
                Text("No familiar signs of pressure").font(.title3.weight(.semibold))
                Text("That does not prove who sent it. If it asks you to do anything, checking for yourself is still worthwhile.").font(.body)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("noCues")
        } else {
            Text("Things to notice").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            CueList(cues: cues)
        }
        Card {
            Text("A way to check").font(.title3.weight(.semibold))
            Text("Leave the message alone for a moment. Open the organization’s own app, or call the number printed on your card or bill.").font(.body)
        }
        let scenario = CueDetector.practice(for: cues)
        Button("Practice this: \(scenario.title.lowercased())") { practice(scenario) }.buttonStyle(MainButtonStyle())
    }

    private func look() {
        isTyping = false
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            problem = "Paste or type the message first."
            return
        }
        problem = nil
        let language = NLLanguageRecognizer()
        language.processString(text)
        let english = language.languageHypotheses(withMaximum: 3)[.english] ?? 0
        mayNotBeEnglish = text.count > 20 && english < 0.5
        cues = CueDetector().cues(in: text)
    }

    private func read(_ item: PhotosPickerItem) async {
        isReading = true
        problem = nil
        defer { isReading = false; picked = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
            let found = try await Self.recognize(data)
            if found.isEmpty {
                problem = "No words were found in that picture. You can type the message instead."
            } else {
                text = found
            }
        } catch {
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

    private let detector = CueDetector()

    var body: some View {
        Page {
            if index < messages.count {
                question(messages[index])
            } else if !messages.isEmpty {
                Text("You read \(messages.count) messages.").font(.largeTitle.bold())
                Text(agreed == messages.count ? "Every choice fit the message." : "\(agreed) choices fit the message. The others are worth another look another day.")
                    .font(.title3)
                Text("Practice like this fades within weeks, so a short visit now and then helps more than a long one.")
                    .font(.title3)
                Button("Done") { dismiss() }.buttonStyle(MainButtonStyle())
            }
        }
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
        VStack(alignment: .leading, spacing: 6) {
            Text(m.sender).font(.headline).foregroundStyle(Color.quietInk)
            Text(m.text).font(.title2).padding(18).background(Color.card, in: .rect(cornerRadius: 20))
        }
        .accessibilityElement(children: .combine)
        if let answer {
            let cues = detector.cues(in: m.text)
            Text(answer == m.deservesCheck ? "That fits." : m.deservesCheck ? "This one deserves a check." : "This one asks nothing of you.")
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("drillFeedback")
            if cues.isEmpty {
                Text("There is no deadline, no request, and no link. Most messages are like this.").font(.title3)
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
