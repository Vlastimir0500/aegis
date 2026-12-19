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
                    // A solid outline keeps the empty steps visible in both appearances.
                    .fill(i < shown ? concern.tint : concern.soft)
                    .overlay { Capsule().strokeBorder(concern.tint, lineWidth: 2) }
                    .frame(height: 12)
                    .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.35).delay(Double(i) * 0.12), value: shown)
            }
        }
        .accessibilityHidden(true) // The heading includes the numeric level.
        .onAppear { shown = concern.segments }
        .onChange(of: concern) { _, new in shown = new.segments }
    }
}

/// The headline of a check: what was found and what to do, with a gentle
/// haptic that matches it. No level is ever presented as a pass.
struct ConcernHeader: View {
    var concern: Concern
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var headingFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            let heading = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            heading {
                Image(systemName: concern.symbol)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(concern.tint)
                    .symbolEffect(.bounce, value: appeared)
                    .accessibilityHidden(true)
                Text(concern.title)
                    .font(.title.bold())
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Text(verbatim: concern.title))
                    .accessibilityValue("Level of concern, \(concern.segments) of 3")
                    .accessibilityFocused($headingFocused)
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
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(concern.tint, lineWidth: 1.5) }
        .onAppear {
            appeared = !reduceMotion
            headingFocused = true
        }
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
            Text("Words to notice").font(.headline).foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            if assessment.text.count > 1_200 {
                Text("Showing an excerpt. Choose a sign below to see its wording.").font(.body)
            }
            #if os(iOS)
            // The spoken element is the text itself. Keep the card margins
            // outside its frame and use opaque ink and paper for the glyphs.
            VStack(alignment: .leading, spacing: 0) {
                let words = marked
                Text(words)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Color.card)
                    .textSelection(.disabled)
                    .allowsHitTesting(false)
                    .accessibilityLabel(Text(verbatim: String(words.characters)))
                    .accessibilityValue(Text(verbatim: selected.map { "Selected sign. " + $0.title } ?? ""))
                    .accessibilityIdentifier("markedMessage")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(.card, radius: 18)
            #else
            Text(marked)
                .font(.title3)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.disabled)
                .allowsHitTesting(false)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.card, in: .rect(cornerRadius: 18))
                .accessibilityIdentifier("markedMessage")
            #endif
        }
    }

    private var marked: AttributedString {
        let full = assessment.text
        let chosen = assessment.cues.first { $0.kind == selected }?.quote
        let start: String.Index
        if let chosen, let range = full.range(of: chosen, options: .caseInsensitive) {
            start = full.count > 1_200 ? full.index(range.lowerBound, offsetBy: -80, limitedBy: full.startIndex) ?? full.startIndex : full.startIndex
        } else {
            start = full.startIndex
        }
        let shown = full[start...].prefix(1_200)
        var a = AttributedString(String(shown))
        a.foregroundColor = Color.ink
        let quotes = assessment.cues.map { ($0.quote, $0.kind == selected) } + assessment.links.map { ($0.original, selected == .link) }
        for (quote, isSelected) in quotes where !quote.isEmpty {
            guard let r = a.range(of: quote, options: .caseInsensitive) else { continue }
            // Keep the same opaque, high-contrast ink across runs, even when
            // two cues overlap. Underlining preserves the cue without color.
            a[r].foregroundColor = Color.ink
            a[r].underlineStyle = Text.LineStyle.single
            if isSelected {
                #if os(iOS)
                a[r].foregroundColor = Color.paper
                a[r].backgroundColor = Color.aegis
                #else
                a[r].backgroundColor = assessment.concern.soft
                #endif
                a[r].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        if start > full.startIndex { a = AttributedString("… ") + a }
        if shown.endIndex < full.endIndex { a.append(AttributedString(" …")) }
        return a
    }
}

#if os(iOS)
private extension View {
    /// Wrap at the proposed width and keep the full height of every line.
    func protectionText(on surface: Color) -> some View {
        lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.ink)
            .background(surface)
    }
}

/// Press feedback changes the border, keeping the text and its surface opaque.
private struct ProtectionButtonStyle: ButtonStyle {
    let surface: Color
    let selected: Bool
    @Environment(\.targetHeight) private var height

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fixedSize(horizontal: false, vertical: true)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .panel(surface, radius: 20, edge: selected || configuration.isPressed ? .aegis : .line,
                   width: configuration.isPressed ? 5 : selected ? 4 : 1.5)
            .contentShape(.rect(cornerRadius: 20))
    }
}

private struct MobileCueLabel: View {
    let cue: Cue
    let selected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var horizontalClass

    private var symbol: some View {
        Image(systemName: selected ? "highlighter" : "hand.tap")
            .foregroundStyle(Color.aegis)
            .accessibilityHidden(true)
    }

    private var title: some View {
        Text(cue.kind.title)
            .font(.title3.bold())
            .protectionText(on: .card)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // A trailing symbol took width from the title at larger text sizes.
            if MobileFamily.isPhone || horizontalClass == .compact || typeSize >= .xLarge {
                symbol
                title
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    title
                    symbol
                }
            }
            Text(verbatim: "“\(cue.quote)”").font(.body).protectionText(on: .card)
            Text(cue.kind.explanation).font(.body).protectionText(on: .card)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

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
                    #if os(iOS)
                    MobileCueLabel(cue: cue, selected: isOn)
                    #else
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(cue.kind.title).font(.title3.bold())
                                .foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: isOn ? "highlighter" : "hand.tap")
                                .foregroundStyle(Color.aegis)
                                .accessibilityHidden(true)
                        }
                        Text(verbatim: "“\(cue.quote)”").font(.body).foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(cue.kind.explanation).font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.ink)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.card, in: .rect(cornerRadius: 20))
                    .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(isOn ? Color.aegis : Color.clear, lineWidth: 3) }
                    .contentShape(.rect(cornerRadius: 20))
                    #endif
                }
                #if os(iOS)
                .buttonStyle(ProtectionButtonStyle(surface: .card, selected: isOn))
                .accessibilityLabel(Text(verbatim: "\(cue.kind.title). “\(cue.quote)” \(cue.kind.explanation)"))
                #else
                .buttonStyle(.plain)
                #endif
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityHint(isOn ? "Removes the emphasis from these words" : "Emphasizes these words in the message")
                .accessibilityIdentifier("cue-\(cue.kind.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: Address clues

struct LinkBreakdown: View {
    var links: [LinkAnalysis]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Addresses in this message").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("linkBreakdown")
            Text("The bold part is a clue. AEGIS did not open the address. It cannot verify who runs the site or where the link might lead.")
                .font(.body)
                #if os(iOS)
                .protectionText(on: .paper)
                #else
                .foregroundStyle(Color.quietInk)
                #endif
            ForEach(links) { link in
                Card {
                    Text(address(link))
                        .font(.title3)
                        #if os(iOS)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(Color.card)
                        #endif
                        .textSelection(.disabled)
                        .allowsHitTesting(false)
                        .accessibilityLabel(Text(verbatim: "Address includes \(link.destination)"))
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
                            Text(verbatim: finding.detail).font(.body)
                                #if os(iOS)
                                .protectionText(on: .card)
                                #endif
                            #if os(iOS)
                            Text(finding.sign.explanation).font(.body).protectionText(on: .card)
                            #else
                            Text(finding.sign.explanation).font(.body).foregroundStyle(Color.quietInk)
                            #endif
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}

extension LinkBreakdown {
    /// Emphasize the estimated domain while preserving the visible prefix.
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

/// The only external handoff is a number entered separately by the person.
enum Reach {
    case call, text

    func destination(for person: TrustedPerson) -> URL? {
        guard let number = person.dialable else { return nil }
        switch self {
        case .call: return URL(string: "tel:\(number)")
        case .text: return URL(string: "sms:\(number)")
        }
    }
}

/// Keep the name and number visible before an optional handoff. This view has
/// no reference to message text, extracted signs, links, codes or images.
struct TrustedAction<Content: View>: View {
    let person: TrustedPerson
    let channel: Reach
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var app
    @State private var reviewing: TrustedPerson?

    var body: some View {
        Button { reviewing = person } label: { content }
            .accessibilityLabel(Text(verbatim: channel == .call ? "Call \(person.name)" : "Ask \(person.name) by text"))
            .accessibilityHint("Review the name and number before you decide")
            // A floating card on iPad cut through the words behind it, and those
            // pieces could not be read with VoiceOver. This decision deserves the
            // whole screen on a phone or tablet.
            #if os(iOS)
            .fullScreenCover(isPresented: isReviewing) { review }
            #else
            .sheet(isPresented: isReviewing) { review.frame(minWidth: 420, minHeight: 500) }
            #endif
    }

    private var isReviewing: Binding<Bool> {
        Binding(get: { reviewing != nil }, set: { if !$0 { reviewing = nil } })
    }

    private var review: some View {
        Page(area: "recipient") {
            if let reviewing, app.preferences.trustedPeople.contains(reviewing),
               let url = channel.destination(for: reviewing) {
                Text(channel == .call ? "Review this call" : "Review this text")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: reviewing.name).font(.title2.weight(.semibold))
                Text(verbatim: reviewing.phone).font(.title3.monospacedDigit())
                    .accessibilityIdentifier("trustedRecipient")
                Text("Check that this is a number you already trust. If you continue, AEGIS shares only the number with the other app.")
                    .font(.title3)
                    .accessibilityIdentifier("trustedPrivacy")
                if channel == .text {
                    Text("No message or screenshot is attached. You could write “Could you call me? I need a second opinion.”")
                        .font(.body)
                        .accessibilityIdentifier("textPrivacy")
                }
                Text("If this device cannot make the connection, use the number above on your phone.")
                    .font(.body).foregroundStyle(Color.quietInk)
                Link(destination: url) {
                    Text(channel == .call ? "Continue to call" : "Open Messages")
                }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("continueTrusted")
            } else {
                Text("This person is no longer available.").font(.title3)
            }
            Button("Cancel") { reviewing = nil }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("cancelTrusted")
        }
    }
}

/// A number can come only from the person's separately saved trusted list.
struct TrustedButtons: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let person = app.preferences.trusted {
            VStack(spacing: 12) {
                TrustedAction(person: person, channel: .text) {
                    Label("Ask \(person.name) by text", systemImage: "message")
                }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("textTrusted")
                TrustedAction(person: person, channel: .call) {
                    Label("Call \(person.name)", systemImage: "phone")
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("callTrusted")
                if app.preferences.trustedPeople.count > 1 {
                    NavigationLink("Choose someone else", value: Destination.trusted)
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("chooseAnotherTrusted")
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
    @State private var pendingRemoval: TrustedPerson?
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var field: Int?

    private var draft: TrustedPerson { TrustedPerson(name: name.trimmingCharacters(in: .whitespaces), phone: phone) }

    var body: some View {
        Page(area: "trusted") {
            Text("Someone to ask").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Choose someone you know. Use a number you already trust. The first person appears on Home. AEGIS stores their name and number here and never contacts them on its own.")
                .font(.title3)
                .foregroundStyle(Color.quietInk)
            if let warning = app.storageWarning { Label(warning, systemImage: "exclamationmark.circle") }
            ForEach(Array(app.preferences.trustedPeople.enumerated()), id: \.offset) { i, person in
                Card {
                    Text(verbatim: person.name)
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("trustedPerson\(i)")
                    Text(verbatim: person.phone).font(.body).foregroundStyle(Color.quietInk)
                    let layout = typeSize >= .xLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                    layout {
                        TrustedAction(person: person, channel: .call) { Label("Call", systemImage: "phone") }
                            .accessibilityIdentifier("reviewCall\(i)")
                        TrustedAction(person: person, channel: .text) { Label("Text", systemImage: "message") }
                            .accessibilityIdentifier("reviewText\(i)")
                    }
                    .buttonStyle(QuietButtonStyle())
                    Button(role: .destructive) { pendingRemoval = person } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(Text(verbatim: "Remove \(person.name)"))
                    .accessibilityIdentifier("removeTrusted\(i)")
                }
            }
            if app.preferences.trustedPeople.count < Preferences.maximumTrustedPeople {
                VStack(alignment: .leading, spacing: 12) {
                    Text(app.preferences.trustedPeople.isEmpty ? "Add a person" : "Add another person")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    TextField("Name", text: $name, prompt: fieldPrompt("Name"))
                        .font(.title3)
                        .padding(16)
                        .panel(.card, radius: 16)
                        .focused($field, equals: 0)
                        .accessibilityIdentifier("trustedName")
                    TextField("Phone number", text: $phone, prompt: fieldPrompt("Phone number"))
                        .font(.title3)
                        .padding(16)
                        .panel(.card, radius: 16)
                        .focused($field, equals: 1)
                        #if os(iOS)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        #endif
                        .accessibilityIdentifier("trustedPhone")
                    if !phone.isEmpty && draft.dialable == nil {
                        Text("Enter 3 to 15 digits. Spaces, brackets and dashes are fine. Put + only at the start.")
                            .font(.body)
                            .foregroundStyle(Color.alert)
                    }
                    Button("Save this person", action: save)
                        .buttonStyle(MainButtonStyle())
                        .disabled(!draft.isComplete)
                        .accessibilityHint(draft.isComplete ? "Saves the name and number on this device" : "Enter a name and valid phone number first")
                        .accessibilityIdentifier("saveTrusted")
                }
            }
        }
        .confirmationDialog("Remove this person from AEGIS?", isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), titleVisibility: .visible, presenting: pendingRemoval) { person in
            Button("Remove", role: .destructive) {
                if let index = app.preferences.trustedPeople.firstIndex(of: person) {
                    app.preferences.trustedPeople.remove(at: index)
                }
            }
            Button("Keep", role: .cancel) {}
        } message: { person in
            Text(verbatim: "\(person.name) · \(person.phone)")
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
        if let warning = app.storageWarning {
            AccessibilityNotification.Announcement(warning).post()
        } else {
            saved += 1
            AccessibilityNotification.Announcement("Saved").post()
        }
    }
}

// MARK: Recovery

struct RecoveryView: View {
    @Environment(\.targetHeight) private var height
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Page(area: "recovery") {
            Text("Let’s take this one step at a time").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("You noticed something, which is the most important step. These tricks are made by professionals to catch careful people.")
                .font(.title3)
                #if os(iOS)
                .protectionText(on: .paper)
                #else
                .foregroundStyle(Color.quietInk)
                #endif
            Text("What happened?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                #if os(iOS)
                .protectionText(on: .paper)
                #endif
            VStack(spacing: 10) {
                ForEach(Mishap.allCases) { m in
                    NavigationLink(value: Destination.recoverySteps(m)) {
                        HStack(spacing: 14) {
                            if !typeSize.isAccessibilitySize {
                                Image(systemName: m.symbol)
                                    .font(.title2)
                                    .foregroundStyle(m == .stillTalking ? Color.alert : Color.aegis)
                                    .frame(width: 34)
                                    .accessibilityHidden(true)
                            }
                            Text(m.title).font(.title3).multilineTextAlignment(.leading)
                                #if os(iOS)
                                .protectionText(on: m == .stillTalking ? .alertSoft : .card)
                                #endif
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward").foregroundStyle(Color.quietInk).accessibilityHidden(true)
                        }
                        .foregroundStyle(Color.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                        .panel(m == .stillTalking ? .alertSoft : .card, radius: 18, edge: m == .stillTalking ? .alert : .line)
                        .contentShape(.rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mishap-\(m.rawValue)")
                }
            }
            TrustedButtons()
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
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let steps = mishap.steps
        Page(area: "steps") {
            Text(mishap.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) {
                let progress = "\(done.count) of \(steps.count) done"
                Text(verbatim: progress)
                    .font(.headline)
                    .foregroundStyle(Color.quietInk)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .accessibilityLabel(Text(verbatim: progress))
                    .accessibilityIdentifier("recoveryProgress")
                ProgressView(value: Double(done.count), total: Double(steps.count))
                    .tint(Color.aegis)
                    .accessibilityHidden(true)
            }
            Button {
                let words = steps.enumerated().map { "Step \($0.offset + 1). \($0.element.title). \($0.element.detail)" }.joined(separator: " ")
                if voiceOver {
                    AccessibilityNotification.Announcement(words).post()
                } else {
                    voice.say(words, rate: app.preferences.speechRate)
                }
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
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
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
                    .accessibilityLabel(Text(verbatim: "Step \(i + 1). \(step.title). \(step.detail)"))
                    .accessibilityHint(isDone ? "Removes the checkmark" : "Marks this step done")
                    .accessibilityIdentifier("step-\(i)")
                    if step.contactsTrustedPerson { TrustedButtons() }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panel(isDone ? .accentSoft : .card, radius: 20, edge: isDone ? .aegis : .line, width: isDone ? 4 : 1.5)
            }
            if done.count == steps.count {
                Card {
                    Label("You did what you can for now", systemImage: "heart")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.aegis)
                    Text("If something else happens, come back here. Asking for help early is always worth it.").font(.body)
                }
                .transition(reduceMotion ? .identity : .scale(scale: 0.95).combined(with: .opacity))
                .accessibilityIdentifier("recoveryDone")
            }
        }
        .sensoryFeedback(trigger: done.count) { _, new in new == steps.count ? .success : nil }
        .onDisappear { voice.stop() }
        .onChange(of: voiceOver) { _, enabled in if enabled { voice.stop() } }
        .onChange(of: phase) { _, state in if state != .active { voice.stop() } }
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
                why: "You can review these texts separately. Some alerts may still come through.", symbol: "person.crop.circle.badge.questionmark"),
        Setting(id: "spam", title: "Filter spam",
                path: "On iOS 26 or later, open Settings › Apps › Messages › Filter Spam.",
                why: "Your iPhone moves likely junk to a Spam folder, where links stay off until you move the message back.", symbol: "xmark.bin"),
        Setting(id: "callers", title: "Screen unknown callers",
                path: "In Settings › Apps › Phone, look for Ask Reason for Calling or Silence. On iOS 18 use Silence Unknown Callers.",
                why: "Your iPhone can ask an unknown caller why they are calling before it rings, or send them to voicemail.", symbol: "phone.badge.waveform"),
        Setting(id: "stolenDevice", title: "Turn on Stolen Device Protection",
                path: "In Settings, open Face ID & Passcode or Touch ID & Passcode, then Stolen Device Protection.",
                why: "Certain actions require your face or fingerprint. Some changes may also require a wait.", symbol: "lock.shield"),
        Setting(id: "report", title: "Report junk when you see it",
                path: "In Messages, look for Report Spam or Report Junk below a message from an unknown sender.",
                why: "Reporting can share the message with Apple or your carrier and delete it. Keep any records you need first.", symbol: "exclamationmark.bubble"),
    ]

    @State private var done: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var horizontalClass

    private func reviewSymbol(_ setting: Setting, reviewed: Bool) -> some View {
        Image(systemName: reviewed ? "checkmark.circle.fill" : setting.symbol)
            .font(.title2)
            .foregroundStyle(Color.aegis)
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func guideDetails(_ setting: Setting, on surface: Color) -> some View {
        Text(setting.path).font(.body.weight(.medium)).protectionText(on: surface)
        Text(setting.why).font(.body).protectionText(on: surface)
    }

    private func iPhoneGuideRow(_ setting: Setting, reviewed: Bool, on surface: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            reviewSymbol(setting, reviewed: reviewed)
            Text(setting.title).font(.title3.bold()).protectionText(on: surface)
            guideDetails(setting, on: surface)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func iPadGuideRow(_ setting: Setting, reviewed: Bool, on surface: Color) -> some View {
        // A narrow iPad window still uses the tablet guide. Only the
        // heading changes its arrangement, so instructions keep their width.
        let heading = typeSize >= .xLarge || horizontalClass == .compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return VStack(alignment: .leading, spacing: 10) {
            heading {
                reviewSymbol(setting, reviewed: reviewed)
                Text(setting.title).font(.title3.weight(.semibold)).protectionText(on: surface)
            }
            guideDetails(setting, on: surface)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    var body: some View {
        Page(area: "protection") {
            Text("Let your iPhone help too").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Use this guide on your iPhone. A checkmark records what you reviewed here. It does not change your settings. Options depend on your software, carrier and region.")
                .font(.title3)
                #if os(iOS)
                .protectionText(on: .paper)
                #else
                .foregroundStyle(Color.quietInk)
                #endif
            ForEach(settings) { s in
                let isDone = done.contains(s.id)
                #if os(iOS)
                let surface = isDone ? Color.accentSoft : Color.card
                #endif
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { if isDone { done.remove(s.id) } else { done.insert(s.id) } }
                } label: {
                    #if os(iOS)
                    if MobileFamily.isPhone {
                        iPhoneGuideRow(s, reviewed: isDone, on: surface)
                    } else {
                        iPadGuideRow(s, reviewed: isDone, on: surface)
                    }
                    #else
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : s.symbol)
                            .font(.title2)
                            .foregroundStyle(Color.aegis)
                            .frame(width: 36)
                            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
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
                    #endif
                }
                #if os(iOS)
                .buttonStyle(ProtectionButtonStyle(surface: surface, selected: isDone))
                .accessibilityLabel(Text(verbatim: "\(s.title). \(s.path) \(s.why)"))
                #else
                .buttonStyle(.plain)
                #endif
                .accessibilityAddTraits(isDone ? .isSelected : [])
                .accessibilityValue(isDone ? "Reviewed" : "Not reviewed")
                .accessibilityHint(isDone ? "Removes the review mark. Your iPhone settings stay the same." : "Marks this guidance as reviewed. Your iPhone settings stay the same.")
                .accessibilityIdentifier("setting-\(s.id)")
            }
            Text("Setting names can differ slightly between iOS versions. None of these settings can catch every unwanted message or call.")
                .font(.body)
                #if os(iOS)
                .protectionText(on: .paper)
                #else
                .foregroundStyle(Color.quietInk)
                #endif
        }
        .sensoryFeedback(.selection, trigger: done)
        .navigationTitle("iPhone settings guide")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
