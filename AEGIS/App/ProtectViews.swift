import SwiftUI

// MARK: Colors and symbols for each level of concern

extension Concern {
    var tint: Color {
        switch self {
        case .noSignsFound: .aegis
        case .worthChecking: .caution
        case .strongSigns, .manyStrongSigns: .alert
        }
    }

    var soft: Color {
        switch self {
        case .noSignsFound: .accentSoft
        case .worthChecking: .cautionSoft
        case .strongSigns, .manyStrongSigns: .alertSoft
        }
    }

    /// Never a check mark: finding nothing is not the same as all clear.
    var symbol: String {
        switch self {
        case .noSignsFound: "eye"
        case .worthChecking: "exclamationmark.circle"
        case .strongSigns: "exclamationmark.triangle"
        case .manyStrongSigns: "hand.raised"
        }
    }
}

// MARK: The level of concern, as a meter that fills

struct ConcernMeter: View {
    var concern: Concern
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(i < shown ? concern.tint : Color.line.opacity(0.35))
                    .frame(height: 12)
                    .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.35).delay(Double(i) * 0.12), value: shown)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level of concern")
        .accessibilityValue("\(concern.segments) of 3")
        .onAppear { shown = concern.segments }
        .onChange(of: concern) { _, new in shown = new.segments }
    }
}

/// The headline of a check: what was found and what to do, with a gentle
/// haptic that matches it. No level is ever presented as a pass.
struct ConcernHeader: View {
    var concern: Concern
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: concern.symbol)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(concern.tint)
                    .symbolEffect(.bounce, value: appeared)
                    .accessibilityHidden(true)
                Text(concern.title)
                    .font(.title.bold())
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("concernTitle")
            }
            ConcernMeter(concern: concern)
            Text(concern.advice)
                .font(.title3)
                .accessibilityIdentifier(concern == .noSignsFound ? "noCues" : "concernAdvice")
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(concern.soft, in: .rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(concern.tint.opacity(0.5), lineWidth: 1.5) }
        .onAppear { appeared = true }
        .sensoryFeedback(trigger: concern) { _, new in
            switch new {
            case .noSignsFound: nil
            case .worthChecking: .impact(weight: .light)
            case .strongSigns, .manyStrongSigns: .warning
            }
        }
    }
}

// MARK: The message itself, with the words that matter marked

struct MarkedMessage: View {
    var assessment: MessageAssessment
    var selected: CueKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("The message, with the words that matter marked").font(.headline).foregroundStyle(Color.quietInk)
            Text(marked)
                .font(.title3)
                .textSelection(.enabled)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.card, in: .rect(cornerRadius: 18))
                .accessibilityIdentifier("markedMessage")
        }
    }

    private var marked: AttributedString {
        let shown = String(assessment.text.prefix(1_200))
        var a = AttributedString(shown)
        let quotes = assessment.cues.map { ($0.quote, $0.kind == selected) } + assessment.links.map { ($0.original, selected == .link) }
        for (quote, isSelected) in quotes where !quote.isEmpty {
            guard let r = a.range(of: quote, options: .caseInsensitive) else { continue }
            a[r].backgroundColor = isSelected ? assessment.concern.tint : assessment.concern.soft
            a[r].foregroundColor = isSelected ? Color.paper : Color.ink
            a[r].underlineStyle = Text.LineStyle.single
        }
        if assessment.text.count > shown.count { a.append(AttributedString(" …")) }
        return a
    }
}

/// Each sign as a card. Tapping one marks its words in the message above.
struct SignCards: View {
    var cues: [Cue]
    @Binding var selected: CueKind?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            ForEach(cues) { cue in
                let isOn = cue.kind == selected
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { selected = isOn ? nil : cue.kind }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(cue.kind.title).font(.title3.weight(.semibold))
                            Spacer(minLength: 8)
                            Image(systemName: isOn ? "highlighter" : "hand.tap")
                                .foregroundStyle(Color.aegis)
                                .accessibilityHidden(true)
                        }
                        Text("“\(cue.quote)”").font(.body).foregroundStyle(Color.quietInk)
                        Text(cue.kind.explanation).font(.body)
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.ink)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.card, in: .rect(cornerRadius: 20))
                    .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(isOn ? Color.aegis : Color.clear, lineWidth: 3) }
                    .contentShape(.rect(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityHint("Marks these words in the message")
                .accessibilityIdentifier("cue-\(cue.kind.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: Where a link really goes

struct LinkBreakdown: View {
    var links: [LinkAnalysis]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where the links really go").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("AEGIS read these addresses without opening them. Only the marked part decides who runs the website.")
                .font(.body)
                .foregroundStyle(Color.quietInk)
            ForEach(links) { link in
                Card {
                    Text(address(link))
                        .font(.title3)
                        .textSelection(.enabled)
                        .accessibilityLabel("Goes to \(link.destination)")
                        .accessibilityIdentifier("linkDestination")
                    if link.findings.isEmpty {
                        Text("Nothing unusual in how this address is written. That cannot show who runs the website.")
                            .font(.body)
                    }
                    ForEach(link.findings, id: \.sign) { finding in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(finding.sign.title, systemImage: finding.sign.weight >= 3 ? "exclamationmark.triangle" : "info.circle")
                                .font(.headline)
                                .foregroundStyle(finding.sign.weight >= 3 ? Color.alert : Color.ink)
                            Text(finding.detail).font(.body)
                            Text(finding.sign.explanation).font(.body).foregroundStyle(Color.quietInk)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .accessibilityIdentifier("linkBreakdown")
    }
}

extension LinkBreakdown {
    /// The deciding part in bold and color, the rest quiet.
    func address(_ link: LinkAnalysis) -> AttributedString {
        var before = AttributedString(link.prefix)
        before.foregroundColor = Color.quietInk
        var deciding = AttributedString(link.destination)
        deciding.foregroundColor = link.weight >= 3 ? Color.alert : Color.aegis
        deciding.inlinePresentationIntent = .stronglyEmphasized
        return before + deciding
    }
}

// MARK: Reaching a trusted person

enum Reach {
    static func call(_ p: TrustedPerson) -> URL? { p.dialable.flatMap { URL(string: "tel:\($0)") } }

    /// A text with the message attached, so the person does not have to copy it.
    static func text(_ p: TrustedPerson, about message: String? = nil) -> URL? {
        guard let number = p.dialable else { return nil }
        guard let message, !message.isEmpty else { return URL(string: "sms:\(number)") }
        let body = "Could you look at this message I received before I do anything? \"\(message.prefix(600))\""
        let encoded = body.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "sms:\(number)&body=\(encoded)")
    }
}

/// Call and text buttons for the trusted person, or a way to add one.
struct TrustedButtons: View {
    var message: String?
    @Environment(AppModel.self) private var app

    var body: some View {
        if let person = app.preferences.trusted {
            VStack(spacing: 12) {
                if let url = Reach.text(person, about: message) {
                    Link(destination: url) { Label("Ask \(person.name) by text", systemImage: "message") }
                        .buttonStyle(MainButtonStyle())
                        .accessibilityIdentifier("textTrusted")
                }
                if let url = Reach.call(person) {
                    Link(destination: url) { Label("Call \(person.name)", systemImage: "phone") }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("callTrusted")
                }
            }
        } else {
            NavigationLink(value: Destination.trusted) {
                Label("Choose someone to ask", systemImage: "person.badge.plus")
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("addTrustedFromCheck")
        }
    }
}

struct TrustedPeopleView: View {
    @Environment(AppModel.self) private var app
    @State private var name = ""
    @State private var phone = ""
    @State private var saved = 0
    @FocusState private var field: Int?

    private var draft: TrustedPerson { TrustedPerson(name: name.trimmingCharacters(in: .whitespaces), phone: phone) }

    var body: some View {
        Page {
            Text("Someone to ask").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Choose a person you trust to look at a message before you act. AEGIS keeps their name and number on this device and never contacts them by itself.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            ForEach(Array(app.preferences.trustedPeople.enumerated()), id: \.offset) { i, person in
                Card {
                    Text(person.name).font(.title3.weight(.semibold))
                    Text(person.phone).font(.body).foregroundStyle(Color.quietInk)
                    HStack(spacing: 12) {
                        if let url = Reach.call(person) {
                            Link(destination: url) { Label("Call", systemImage: "phone") }.buttonStyle(QuietButtonStyle())
                        }
                        Button(role: .destructive) { app.preferences.trustedPeople.remove(at: i) } label: {
                            Label("Remove", systemImage: "trash")
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("removeTrusted\(i)")
                    }
                }
                .accessibilityIdentifier("trustedPerson\(i)")
            }
            if app.preferences.trustedPeople.count < Preferences.maximumTrustedPeople {
                VStack(alignment: .leading, spacing: 12) {
                    Text(app.preferences.trustedPeople.isEmpty ? "Add a person" : "Add another person")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    TextField("Name", text: $name)
                        .font(.title3)
                        .padding(16)
                        .background(Color.card, in: .rect(cornerRadius: 16))
                        .focused($field, equals: 0)
                        .accessibilityIdentifier("trustedName")
                    TextField("Phone number", text: $phone)
                        .font(.title3)
                        .padding(16)
                        .background(Color.card, in: .rect(cornerRadius: 16))
                        .focused($field, equals: 1)
                        #if os(iOS)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        #endif
                        .accessibilityIdentifier("trustedPhone")
                    if !phone.isEmpty && draft.dialable == nil {
                        Text("Use digits, spaces, brackets or dashes, with + only at the start.")
                            .font(.body)
                            .foregroundStyle(Color.alert)
                    }
                    Button("Save this person", action: save)
                        .buttonStyle(MainButtonStyle())
                        .disabled(!draft.isComplete)
                        .opacity(draft.isComplete ? 1 : 0.55)
                        .accessibilityIdentifier("saveTrusted")
                }
            }
        }
        .sensoryFeedback(.success, trigger: saved)
        .navigationTitle("Someone to ask")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func save() {
        guard draft.isComplete, app.preferences.trustedPeople.count < Preferences.maximumTrustedPeople else { return }
        app.preferences.trustedPeople.append(draft)
        name = ""
        phone = ""
        field = nil
        saved += 1
        AccessibilityNotification.Announcement("Saved").post()
    }
}

// MARK: Recovery

struct RecoveryView: View {
    var body: some View {
        Page {
            Text("Let’s take this one step at a time").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("You noticed something, which is the most important step. These tricks are made by professionals to catch careful people.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            TrustedButtons()
            Text("What happened?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            VStack(spacing: 10) {
                ForEach(Mishap.allCases) { m in
                    NavigationLink(value: Destination.recoverySteps(m)) {
                        HStack(spacing: 14) {
                            Image(systemName: m.symbol)
                                .font(.title2)
                                .foregroundStyle(m == .stillTalking ? Color.alert : Color.aegis)
                                .frame(width: 34)
                                .accessibilityHidden(true)
                            Text(m.title).font(.title3).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward").foregroundStyle(Color.quietInk).accessibilityHidden(true)
                        }
                        .foregroundStyle(Color.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(m == .stillTalking ? Color.alertSoft : Color.card, in: .rect(cornerRadius: 18))
                        .contentShape(.rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mishap-\(m.rawValue)")
                }
            }
        }
        .navigationTitle("Something went wrong")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct RecoveryStepsView: View {
    var mishap: Mishap
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var done: Set<Int> = []
    @State private var voice = Voice()

    var body: some View {
        let steps = mishap.steps
        Page {
            Text(mishap.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) {
                let progress = "\(done.count) of \(steps.count) done"
                Text(verbatim: progress)
                    .font(.headline)
                    .foregroundStyle(Color.quietInk)
                    .contentTransition(.numericText())
                    .accessibilityLabel(Text(verbatim: progress))
                    .accessibilityIdentifier("recoveryProgress")
                ProgressView(value: Double(done.count), total: Double(steps.count))
                    .tint(Color.aegis)
                    .accessibilityHidden(true)
            }
            Button {
                voice.say(steps.enumerated().map { "Step \($0.offset + 1). \($0.element.title). \($0.element.detail)" }.joined(separator: " "),
                          rate: app.preferences.speechRate)
            } label: { Label("Read these steps aloud", systemImage: "speaker.wave.2") }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("readSteps")
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                let isDone = done.contains(i)
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.3)) {
                            if isDone { done.remove(i) } else { done.insert(i) }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isDone ? "checkmark.circle.fill" : "\(i + 1).circle")
                                .font(.title)
                                .foregroundStyle(Color.aegis)
                                .contentTransition(.symbolEffect(.replace))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(step.title).font(.title3.weight(.semibold))
                                Text(step.detail).font(.body)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Color.ink)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isDone ? .isSelected : [])
                    .accessibilityHint(isDone ? "Marked done" : "Marks this step done")
                    .accessibilityIdentifier("step-\(i)")
                    if step.contactsTrustedPerson { TrustedButtons() }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isDone ? Color.accentSoft : Color.card, in: .rect(cornerRadius: 20))
            }
            if done.count == steps.count {
                Card {
                    Label("You did what you can for now", systemImage: "heart")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.aegis)
                    Text("If something else happens, come back here. Asking for help early is always worth it.").font(.body)
                }
                .transition(.scale(scale: 0.95).combined(with: .opacity))
                .accessibilityIdentifier("recoveryDone")
            }
        }
        .sensoryFeedback(trigger: done.count) { _, new in new == steps.count ? .success : nil }
        .onDisappear { voice.stop() }
        .navigationTitle("What to do now")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: The iPhone's own protection

struct ProtectionSetupView: View {
    private struct Setting: Identifiable {
        let id: String
        let title: String
        let path: String
        let why: String
        let symbol: String
    }

    private let settings = [
        Setting(id: "unknownSenders", title: "Sort texts from unknown senders",
                path: "Settings › Apps › Messages › Screen Unknown Senders. On iOS 18 it is called Filter Unknown Senders.",
                why: "Texts from numbers that are not in your contacts wait in a separate list instead of interrupting you.", symbol: "person.crop.circle.badge.questionmark"),
        Setting(id: "spam", title: "Filter spam",
                path: "Settings › Apps › Messages › Filter Spam.",
                why: "Your iPhone moves likely junk to a Spam folder, where links stay off until you move the message back.", symbol: "xmark.bin"),
        Setting(id: "callers", title: "Screen unknown callers",
                path: "Settings › Apps › Phone › Screen Unknown Callers. On iOS 18 use Silence Unknown Callers.",
                why: "Your iPhone can ask an unknown caller why they are calling before it rings, or send them to voicemail.", symbol: "phone.badge.waveform"),
        Setting(id: "stolenDevice", title: "Turn on Stolen Device Protection",
                path: "Settings › Face ID & Passcode › Stolen Device Protection.",
                why: "If someone learns your passcode, important changes still need your face or fingerprint and, away from home, a delay.", symbol: "lock.shield"),
        Setting(id: "report", title: "Report junk when you see it",
                path: "In Messages, open the conversation and tap Report Junk under the message.",
                why: "Reporting helps Apple and your carrier spot the same messages sent to other people.", symbol: "exclamationmark.bubble"),
    ]

    @State private var done: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Page {
            Text("Let your iPhone help too").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Apple keeps your messages and calls private, even from apps like AEGIS. So AEGIS cannot screen them for you. These settings on your iPhone can, and they work all the time.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            ForEach(settings) { s in
                let isDone = done.contains(s.id)
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { if isDone { done.remove(s.id) } else { done.insert(s.id) } }
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : s.symbol)
                            .font(.title2)
                            .foregroundStyle(Color.aegis)
                            .frame(width: 36)
                            .contentTransition(.symbolEffect(.replace))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s.title).font(.title3.weight(.semibold))
                            Text(s.path).font(.body.weight(.medium))
                            Text(s.why).font(.body).foregroundStyle(Color.quietInk)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Color.ink)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(isDone ? Color.accentSoft : Color.card, in: .rect(cornerRadius: 20))
                    .contentShape(.rect(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isDone ? .isSelected : [])
                .accessibilityHint(isDone ? "Marked done" : "Marks this as done")
                .accessibilityIdentifier("setting-\(s.id)")
            }
            Text("Setting names can differ slightly between iOS versions. None of these settings can catch every unwanted message or call.")
                .font(.body)
                .foregroundStyle(Color.quietInk)
        }
        .sensoryFeedback(.selection, trigger: done)
        .navigationTitle("Protect this iPhone")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
