import SwiftUI

enum Destination: Hashable {
    case story, rehearsal(ScenarioID), checkMessage, drill, progress, explanation, settings
    case recovery, recoverySteps(Mishap), trusted, protection
}

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var path: [Destination] = []
    @State private var didErase = false
    @State private var appeared = false

    // Expose the environment actually received by SwiftUI so that a launch
    // argument ignored by a simulator cannot silently pass the large-text test.
    private var headingID: String {
        if typeSize == .accessibility5 { return "largestHome" }
        return scheme == .dark ? "darkHome" : "lightHome"
    }

    var body: some View {
        NavigationStack(path: $path) {
            Page(area: "home", spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What would you like to do?")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(headingID)
                    Text("Check a message, find recovery steps or practice at your own pace.")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.title3)
                        .macReadingWeight()
                        .foregroundStyle(Color.ink)
                }
                if let warning = app.storageWarning {
                    Label(warning, systemImage: "exclamationmark.circle")
                        .font(.body)
                        .accessibilityIdentifier("storageWarning")
                } else if didErase {
                    Label("Practice and settings cleared on this device.", systemImage: "checkmark.circle")
                        .font(.body)
                        .accessibilityIdentifier("practiceCleared")
                }

                Button { path.append(.checkMessage) } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.system(size: 38, weight: .semibold))
                                .symbolEffect(.bounce, value: appeared)
                                .accessibilityHidden(true)
                            Spacer(minLength: 0)
                            if !typeSize.isAccessibilitySize {
                                Image(systemName: "arrow.forward.circle.fill").font(.title).accessibilityHidden(true)
                            }
                        }
                        Text("Check a message").font(.title.bold())
                        Text("Paste it, choose a screenshot or try an example. Look for warning signs without opening a link.")
                            .font(.body)
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.paper)
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.aegis, in: .rect(cornerRadius: 26))
                    .contentShape(.rect(cornerRadius: 26))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Check a message")
                .accessibilityHint("Paste text, choose a screenshot or try an example")
                .accessibilityIdentifier("checkMessage")

                let tiles = typeSize >= .xLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                tiles {
                    tile("Something went wrong", "lifepreserver", tint: .alert, soft: .alertSoft) { path.append(.recovery) }
                        .accessibilityIdentifier("recovery")
                    if let person = app.preferences.trusted {
                        TrustedAction(person: person, channel: .call) {
                            tileLabel("Call \(person.name)", "phone.fill", tint: .aegis, soft: .accentSoft)
                        }
                            .buttonStyle(PressableStyle())
                            .accessibilityIdentifier("homeCallTrusted")
                    } else {
                        tile("Someone to ask", "person.2", tint: .aegis, soft: .accentSoft) { path.append(.trusted) }
                            .accessibilityIdentifier("trusted")
                    }
                }
                VStack(spacing: 0) {
                    row("Let your iPhone help too", "lock.shield", .protection, id: "protectionSetup")
                    if app.preferences.trusted != nil {
                        RowRule().padding(.leading, 64)
                        row("People to ask", "person.2", .trusted, id: "trusted")
                    }
                }
                .panel(.card, radius: 22)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Practice").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("No money moves and no messages are sent during practice.")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.body)
                        .macReadingWeight()
                        .foregroundStyle(Color.ink)
                }
                #if os(iOS)
                .foregroundStyle(Color.ink)
                .background(Color.paper)
                #endif
                .padding(.top, 8)
                Button { path.append(.story) } label: {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Asha’s message").font(.title2.weight(.semibold))
                            Text("Check a delivery fee in a three-minute story").font(.body)
                        }
                        Spacer(minLength: 0)
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "play.circle.fill").font(.largeTitle).accessibilityHidden(true)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    #if os(iOS)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    #else
                    .foregroundStyle(Color.aegis)
                    #endif
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel(.accentSoft, radius: 22, edge: .aegis)
                    .contentShape(.rect(cornerRadius: 22))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Asha’s message")
                .accessibilityHint("Practice checking a delivery fee in a three-minute story")
                .accessibilityIdentifier("story")

                VStack(spacing: 0) {
                    ForEach(ScenarioID.allCases, id: \.self) { s in
                        if s != ScenarioID.allCases.first { RowRule().padding(.leading, 64) }
                        row(s.title, s.symbol, .rehearsal(s), id: s.rawValue,
                            note: !app.learner.records.isEmpty && s == app.learner.suggestion ? "A good one for today" : nil)
                    }
                }
                .panel(.card, radius: 22)

                VStack(spacing: 0) {
                    row("Practice reading messages", "envelope.open", .drill, id: "drill")
                    RowRule().padding(.leading, 64)
                    row("My independence", "circle.dotted.circle", .progress, id: "progress")
                }
                .panel(.card, radius: 22)
            }
            #if os(macOS)
            .accessibilityLabel("AEGIS home")
            #endif
            .navigationTitle("AEGIS")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                #if os(iOS)
                PlainBarItem(placement: .topBarTrailing) {
                    settingsButton.labelStyle(.iconOnly).foregroundStyle(Color.ink).frame(minWidth: 44, minHeight: 44)
                }
                #else
                settingsButton
                #endif
            }
            .navigationDestination(for: Destination.self) { d in
                #if os(iOS)
                destination(d).modifier(PlainBack())
                #else
                destination(d)
                #endif
            }
        }
        #if os(macOS)
        .background { WindowName(name: "AEGIS").accessibilityHidden(true) }
        #endif
        .tint(.aegis)
        .environment(\.targetHeight, app.preferences.targetSize.rawValue)
        .onChange(of: app.erasureID) {
            // Dismiss old summaries and rehearsals in every open window.
            path.removeAll()
            didErase = true
        }
        .onChange(of: path) { if !path.isEmpty { didErase = false } }
        .onAppear { appeared = !reduceMotion }
        .onChange(of: app.requestedScenario, initial: true) { _, s in
            guard let s else { return }
            path = [.rehearsal(s)]
            app.requestedScenario = nil
        }
    }

    private var settingsButton: some View {
        Button("Settings", systemImage: "gearshape") { path.append(.settings) }
            .accessibilityLabel("Settings")
            .accessibilityHint("Change guidance, button size or saved data")
            .accessibilityIdentifier("settings")
    }

    @ViewBuilder private func destination(_ d: Destination) -> some View {
        switch d {
        case .story: StoryView()
        case .rehearsal(let s): RehearsalFlow(scenario: s)
        case .checkMessage: MessageCheckView { path = [.rehearsal($0)] }
        case .drill: DrillView()
        case .progress: IndependenceView()
        case .explanation: ExplanationView()
        case .settings: SettingsView()
        case .recovery: RecoveryView()
        case .recoverySteps(let m): RecoveryStepsView(mishap: m)
        case .trusted: TrustedPeopleView()
        case .protection: ProtectionSetupView()
        }
    }

    private func tileLabel(_ title: String, _ symbol: String, tint: Color, soft: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.title).foregroundStyle(tint).accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .panel(soft, radius: 22, edge: tint)
        .contentShape(.rect(cornerRadius: 22))
    }

    private func tile(_ title: String, _ symbol: String, tint: Color, soft: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { tileLabel(title, symbol, tint: tint, soft: soft) }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text(verbatim: title))
    }

    private func row(_ title: String, _ symbol: String, _ d: Destination, id: String, note: String? = nil) -> some View {
        Button { path.append(d) } label: {
            HStack(spacing: 16) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: symbol)
                        .font(.title2)
                        .foregroundStyle(Color.aegis)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3)
                    if let note { Text(note).font(.body).foregroundStyle(Color.ink) }
                }
                #if os(iOS)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .background(Color.card)
                #endif
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "chevron.forward").font(.body).foregroundStyle(Color.ink).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: app.preferences.targetSize.rawValue)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [title, note].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityIdentifier(id)
    }
}
