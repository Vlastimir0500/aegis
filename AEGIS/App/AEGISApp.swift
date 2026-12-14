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
            HomeView()
                .environment(model)
        }
        #if os(macOS)
        .defaultSize(width: 980, height: 820)
        #endif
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
