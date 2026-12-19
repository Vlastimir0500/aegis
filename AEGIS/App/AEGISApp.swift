import AppIntents
import SwiftUI

@main
struct AEGISApp: App {
    @State private var model: AppModel

    init() {
        // UI tests use throwaway storage and no speech.
        let isTesting = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        let model = AppModel(inMemory: isTesting)
        if isTesting { model.preferences.readsAloud = false }
        _model = State(initialValue: model)
        AppDependencyManager.shared.add(dependency: model)
    }

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("--type-probe") { TypeProbe() } else {
            HomeView()
                .environment(model)
            }
        }
        #if os(macOS)
        .defaultSize(width: 980, height: 820)
        #endif
    }
}

struct TypeProbe: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(["A", "B"], id: \.self) { set in
                ForEach([13, 15, 16, 17, 18, 20], id: \.self) { size in
                    ForEach(["ink", "quiet"], id: \.self) { tone in
                        HStack(spacing: 12) {
                            ForEach(["regular", "medium", "semibold"], id: \.self) { weight in
                                Text(set == "A" ? "Check another way first." : "Nothing unusual in this.")
                                    .font(.system(size: CGFloat(size), weight: weight == "regular" ? .regular : weight == "medium" ? .medium : .semibold))
                                    .foregroundStyle(tone == "ink" ? Color.ink : Color.quietInk)
                                    .accessibilityIdentifier("probe-\(size)-\(weight)-\(tone)-\(set)")
                                    .frame(width: 290, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.paper)
    }
}

// MARK: Shortcuts and Siri

extension ScenarioID: AppEnum {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Practice"
    public static let caseDisplayRepresentations: [ScenarioID: DisplayRepresentation] = [
        .sendMoney: "Send money",
        .deliveryMessage: "Check a delivery message",
        .videoCall: "Video call family",
        .payBill: "Pay a bill",
        .unfamiliarScreen: "Make sense of a new screen",
    ]
}

struct PracticeIntent: AppIntent {
    static let title: LocalizedStringResource = "Practice a Task"
    static let description = IntentDescription("Opens a pretend task in AEGIS.")
    static let openAppWhenRun = true

    @Parameter(title: "Task") var task: ScenarioID
    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        model.requestedScenario = task
        return .result()
    }
}

struct AegisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PracticeIntent(), phrases: ["Practice with \(.applicationName)", "Practice \(\.$task) with \(.applicationName)"],
                    shortTitle: "Practice", systemImageName: "hand.tap")
    }
}
