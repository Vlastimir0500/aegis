import Foundation

/// How a rehearsal ended.
public enum TaskOutcome: String, Codable, Sendable {
    case completed
    /// Finished, but with the wrong result: wrong person, wrong amount, unsafe link.
    case wrongResult
    case stopped
}

public struct StepRecord: Equatable, Codable, Sendable {
    public var skill: SkillID
    public var stakes: Stakes
    public var help: AssistanceLevel
    public var errors: Int
    public var finished: Bool

    public init(skill: SkillID, stakes: Stakes, help: AssistanceLevel, errors: Int, finished: Bool) {
        self.skill = skill
        self.stakes = stakes
        self.help = help
        self.errors = errors
        self.finished = finished
    }
}

public struct TaskRecord: Equatable, Codable, Sendable {
    public var scenario: ScenarioID
    public var variationKey: String
    public var familiarity: Familiarity
    public var outcome: TaskOutcome
    /// Every step the task requires, including any never reached.
    public var steps: [StepRecord]
    public var date: Date
    /// Days since this scenario was last rehearsed; `nil` the first time.
    public var daysSinceLast: Double?

    public init(scenario: ScenarioID, variationKey: String, familiarity: Familiarity, outcome: TaskOutcome,
                steps: [StepRecord], date: Date, daysSinceLast: Double?) {
        self.scenario = scenario
        self.variationKey = variationKey
        self.familiarity = familiarity
        self.outcome = outcome
        self.steps = steps
        self.date = date
        self.daysSinceLast = daysSinceLast
    }

    /// Steps finished with no help and no mistakes.
    public var stepsAlone: Int { steps.count { $0.finished && $0.help == .independent && $0.errors == 0 } }
}

/// A transparent 0–1 measure of how independently someone completes a task.
///
/// Attempt score   S = G · Σ wᵢ cᵢ / Σ wᵢ
///   cᵢ = credit(help) · 0.75^errors for a finished step, 0 otherwise
///   wᵢ = 2 for steps that move money or reveal codes, 1 otherwise
///   G  = 1 if completed, 0 if the result was wrong, ½ if stopped part-way
///
/// Index           I = 0.45·practiced + 0.35·unfamiliar + 0.20·after a break
///
/// A component that has not been measured contributes nothing, and the display
/// says it has not been measured. So the index cannot reach 1 until someone has
/// succeeded alone, on a new layout, and after at least a day away.
public enum IndependenceIndex {
    public static let credit: [Double] = [1, 0.7, 0.4, 0.1]
    public static let errorFactor = 0.75
    public static let weights = (practiced: 0.45, unfamiliar: 0.35, retained: 0.20)
    /// Weight of an attempt relative to the one after it.
    public static let recency = 0.6
    /// A gap counts as a retention test from this many days.
    public static let retentionGap = 1.0

    public static func score(_ t: TaskRecord) -> Double {
        let gate: Double = switch t.outcome {
        case .completed: 1
        case .stopped: 0.5
        case .wrongResult: 0
        }
        // "Completed" with unfinished steps is contradictory; trust the steps.
        let consistent = t.outcome != .completed || t.steps.allSatisfy(\.finished)
        var earned = 0.0, possible = 0.0
        for s in t.steps {
            let w = s.stakes == .high ? 2.0 : 1.0
            possible += w
            if s.finished { earned += w * credit[s.help.rawValue] * pow(errorFactor, Double(max(0, s.errors))) }
        }
        guard possible > 0 else { return 0 }
        return (consistent ? gate : min(gate, 0.5)) * earned / possible
    }

    public struct Summary: Equatable, Sendable {
        /// `nil` means not measured yet, which is different from zero.
        public var practiced: Double?
        public var unfamiliar: Double?
        public var retained: Double?
        public var attempts: Int

        public var index: Double {
            weights.practiced * (practiced ?? 0) + weights.unfamiliar * (unfamiliar ?? 0) + weights.retained * (retained ?? 0)
        }
        /// Highest index reachable with what has been measured so far.
        public var measurable: Double {
            (practiced == nil ? 0 : weights.practiced) + (unfamiliar == nil ? 0 : weights.unfamiliar)
                + (retained == nil ? 0 : weights.retained)
        }
    }

    public static func summarize(_ records: [TaskRecord]) -> Summary {
        let ordered = records.sorted { $0.date < $1.date }
        return Summary(
            practiced: recent(ordered.filter { $0.familiarity == .practiced }),
            unfamiliar: recent(ordered.filter { $0.familiarity == .unfamiliar }),
            retained: recent(ordered.filter { ($0.daysSinceLast ?? 0) >= retentionGap }),
            attempts: records.count
        )
    }

    private static func recent(_ r: [TaskRecord]) -> Double? {
        guard !r.isEmpty else { return nil }
        var total = 0.0, mass = 0.0, w = 1.0
        for t in r.reversed() {
            total += w * score(t)
            mass += w
            w *= recency
        }
        return total / mass
    }
}
