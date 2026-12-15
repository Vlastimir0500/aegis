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
    /// People to ask before acting on a message. On this device only.
    var trustedPeople: [TrustedPerson] = []

    static let maximumTrustedPeople = 3

    init() {}

    /// Older saves lack newer fields. Missing values take their defaults, so
    /// an update never discards someone's saved practice.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        readsAloud = try c.decodeIfPresent(Bool.self, forKey: .readsAloud) ?? d.readsAloud
        speechRate = try c.decodeIfPresent(Double.self, forKey: .speechRate) ?? d.speechRate
        paceMultiplier = try c.decodeIfPresent(Double.self, forKey: .paceMultiplier) ?? d.paceMultiplier
        targetSize = try c.decodeIfPresent(TargetSize.self, forKey: .targetSize) ?? d.targetSize
        declinedSizes = try c.decodeIfPresent(Set<TargetSize>.self, forKey: .declinedSizes) ?? d.declinedSizes
        opening = try c.decodeIfPresent(Opening.self, forKey: .opening) ?? d.opening
        trustedPeople = try c.decodeIfPresent([TrustedPerson].self, forKey: .trustedPeople) ?? d.trustedPeople
    }

    /// The first person who can be called or messaged.
    var trusted: TrustedPerson? { trustedPeople.first { $0.isComplete } }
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
    private var canSave = false
    private(set) var storageWarning: String?
    /// Invalidates copies of the learner held by other open windows.
    private(set) var erasureID = UUID()

    init(inMemory: Bool = false) {
        let storage = ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        // If storage is unavailable, practice can continue in memory.
        let container = try? ModelContainer(for: SavedPractice.self, configurations: storage)
        context = container.map { ModelContext($0) }
        load()
    }

    private func load() {
        do {
            guard let context else { throw CocoaError(.fileReadUnknown) }
            if let found = try context.fetch(FetchDescriptor<SavedPractice>()).first {
                let decoder = JSONDecoder()
                // Decode both values before publishing either. A failed read
                // must never replace previously saved practice with defaults.
                let history = try decoder.decode(Learner.self, from: found.learner)
                let choices = try decoder.decode(Preferences.self, from: found.preferences)
                learner = history
                preferences = choices
                saved = found
            }
            canSave = true
        } catch {
            storageWarning = "Saved practice could not be opened. You can still practice, but changes will last only until you close AEGIS."
        }
    }

    func keep(_ updated: Learner) {
        learner = updated
        save()
    }

    func eraseEverything() {
        do {
            guard let context else { throw CocoaError(.fileWriteUnknown) }
            for record in try context.fetch(FetchDescriptor<SavedPractice>()) { context.delete(record) }
            try context.save()
            canSave = false
            saved = nil
            learner = Learner()
            preferences = Preferences()
            storageWarning = nil
            canSave = true
            erasureID = UUID()
        } catch {
            context?.rollback()
            canSave = false
            storageWarning = "AEGIS could not erase your practice. New changes will stay in memory only. Please try again."
        }
    }

    private func save() {
        guard canSave, let context else { return }
        do {
            let encoder = JSONEncoder()
            let l = try encoder.encode(learner)
            let p = try encoder.encode(preferences)
            if let saved {
                saved.learner = l
                saved.preferences = p
            } else {
                let new = SavedPractice(learner: l, preferences: p)
                context.insert(new)
                saved = new
            }
            try context.save()
            storageWarning = nil
        } catch {
            storageWarning = "AEGIS could not save your latest changes. You can keep practicing, but they may be lost when you close the app."
        }
    }

    var sizeSuggestion: TargetSize? {
        TargetSize.suggestion(from: learner.motor, current: preferences.targetSize, declined: preferences.declinedSizes)
    }
}
