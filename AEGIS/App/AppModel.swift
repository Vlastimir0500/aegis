import SwiftData
import SwiftUI

/// Choices that belong to the person. AEGIS may suggest; it never changes these.
struct Preferences: Codable, Equatable {
    var readsAloud = true
    var speechRate = 0.46
    /// Multiplies how long help waits. 1 follows the person's own usual pace.
    var paceMultiplier = 1.0
    var targetSize = TargetSize.standard
    var declinedSizes: Set<TargetSize> = []
    var opening = Opening.showMeFirst
}

/// The only thing AEGIS stores, on this device only.
@Model
final class SavedPractice {
    var learner: Data
    var preferences: Data

    init(learner: Data, preferences: Data) {
        self.learner = learner
        self.preferences = preferences
    }
}

@MainActor
@Observable
final class AppModel {
    private(set) var learner = Learner()
    var preferences = Preferences() {
        didSet { if preferences != oldValue { save() } }
    }
    /// Set by a Shortcut or Siri to open a rehearsal.
    var requestedScenario: ScenarioID?

    private let context: ModelContext?
    private var saved: SavedPractice?

    init(inMemory: Bool = false) {
        let storage = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        // If storage is unavailable, practice still works; it is just not kept.
        let container = try? ModelContainer(for: SavedPractice.self, configurations: storage)
        context = container.map { ModelContext($0) }
        load()
    }

    private func load() {
        guard let found = try? context?.fetch(FetchDescriptor<SavedPractice>()).first else { return }
        saved = found
        let decoder = JSONDecoder()
        learner = (try? decoder.decode(Learner.self, from: found.learner)) ?? Learner()
        preferences = (try? decoder.decode(Preferences.self, from: found.preferences)) ?? Preferences()
    }

    func keep(_ updated: Learner) {
        learner = updated
        save()
    }

    func eraseEverything() {
        learner = Learner()
        if let saved { context?.delete(saved) }
        saved = nil
        preferences = Preferences()
        save()
    }

    private func save() {
        guard let context else { return }
        let encoder = JSONEncoder()
        guard let l = try? encoder.encode(learner), let p = try? encoder.encode(preferences) else { return }
        if let saved {
            saved.learner = l
            saved.preferences = p
        } else {
            let new = SavedPractice(learner: l, preferences: p)
            context.insert(new)
            saved = new
        }
        try? context.save()
    }

    var sizeSuggestion: TargetSize? {
        TargetSize.suggestion(from: learner.motor, current: preferences.targetSize, declined: preferences.declinedSizes)
    }
}
