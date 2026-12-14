import SwiftUI

enum Destination: Hashable {
    case story, rehearsal(ScenarioID), checkMessage, drill, progress, explanation, settings
}

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @State private var path: [Destination] = []
    @State private var didErase = false

    // Expose the environment actually received by SwiftUI so that a launch
    // argument ignored by a simulator cannot silently pass the large-text test.
    private var headingID: String {
        if typeSize == .accessibility5 { return "largestHome" }
        return scheme == .dark ? "darkHome" : "lightHome"
    }

    var body: some View {
        NavigationStack(path: $path) {
            Page(spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What would you like to practice?")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(headingID)
                    Text("Practice at your own pace. No money moves and no messages are sent.")
                        .font(.title3)
                        .foregroundStyle(Color.quietInk)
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
                Button { path.append(.story) } label: {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Asha’s message").font(.title2.weight(.semibold))
                            Text("Check a delivery fee in a three-minute story").font(.body)
                        }
                        Spacer(minLength: 0)
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "play.fill").font(.title2).accessibilityHidden(true)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.paper)
                    .padding(22)
                    .background(Color.aegis, in: .rect(cornerRadius: 22))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("story")

                VStack(spacing: 0) {
                    ForEach(ScenarioID.allCases, id: \.self) { s in
                        if s != ScenarioID.allCases.first { Divider().padding(.leading, 64) }
                        row(s.title, s.symbol, .rehearsal(s), id: s.rawValue,
                            note: !app.learner.records.isEmpty && s == app.learner.suggestion ? "A good one for today" : nil)
                    }
                }
                .background(Color.card, in: .rect(cornerRadius: 22))

                VStack(spacing: 0) {
                    row("I received a confusing message", "text.magnifyingglass", .checkMessage, id: "checkMessage")
                    Divider().padding(.leading, 64)
                    row("Practice reading messages", "envelope.open", .drill, id: "drill")
                    Divider().padding(.leading, 64)
                    row("My independence", "circle.dotted.circle", .progress, id: "progress")
                }
                .background(Color.card, in: .rect(cornerRadius: 22))
            }
            .navigationTitle("AEGIS")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                Button("Settings", systemImage: "gearshape") { path.append(.settings) }
                    .accessibilityIdentifier("settings")
            }
            .navigationDestination(for: Destination.self) { d in
                switch d {
                case .story: StoryView()
                case .rehearsal(let s): RehearsalFlow(scenario: s)
                case .checkMessage: MessageCheckView { path = [.rehearsal($0)] }
                case .drill: DrillView()
                case .progress: IndependenceView()
                case .explanation: ExplanationView()
                case .settings: SettingsView()
                }
            }
        }
        .tint(.aegis)
        .environment(\.targetHeight, app.preferences.targetSize.rawValue)
        .onChange(of: app.erasureID) {
            // Dismiss old summaries and rehearsals in every open window.
            path.removeAll()
            didErase = true
        }
        .onChange(of: path) { if !path.isEmpty { didErase = false } }
        .onChange(of: app.requestedScenario, initial: true) { _, s in
            guard let s else { return }
            path = [.rehearsal(s)]
            app.requestedScenario = nil
        }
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
                    if let note { Text(note).font(.body).foregroundStyle(Color.quietInk) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "chevron.forward").font(.body).foregroundStyle(Color.quietInk).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: app.preferences.targetSize.rawValue)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
