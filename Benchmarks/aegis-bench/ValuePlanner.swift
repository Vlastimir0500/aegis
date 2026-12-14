import AEGISCore
import Foundation

/// A candidate way to suggest practice. Not used in the app: it failed the rule
/// fixed before it was tested, which was to beat simple rotation clearly.
///
/// It asks the skill model one question about each rehearsal: if it were done
/// now, how much more would this person still understand a month from today than
/// if it were not? Spacing, forgetting, and weak skills all follow from that
/// one question, because the model already contains them. A skill practiced
/// minutes ago gains little. One that is fading, but not gone, gains most.
enum ValuePlanner {
    static let horizonDays = 30.0

    /// Expected gain in understanding after the horizon, summed over skills.
    static func value(of scenario: ScenarioID, for learner: Learner, at date: Date) -> Double {
        let skills = Set(ScenarioLibrary.make(scenario).steps.map(\.skill))
        // Sorted, so that the sum is identical on every run.
        return skills.sorted { $0.rawValue < $1.rawValue }.reduce(0) { total, skill in
            total + gain(from: learner.belief(skill), help: learner.policies[skill]?.practiced.level ?? .demonstration, at: date)
        }
    }

    /// The most valuable rehearsal. Equal values go to the one left longest.
    static func next(for learner: Learner, at date: Date) -> ScenarioID {
        func lastDone(_ s: ScenarioID) -> Date { learner.records.last { $0.scenario == s }?.date ?? .distantPast }
        var best = ScenarioID.allCases[0], bestValue = -Double.infinity
        for s in ScenarioID.allCases {
            let v = value(of: s, for: learner, at: date)
            if v > bestValue + 1e-9 || (abs(v - bestValue) <= 1e-9 && lastDone(s) < lastDone(best)) { (best, bestValue) = (s, v) }
        }
        return best
    }

    static func gain(from belief: SkillBelief, help: AssistanceLevel, at date: Date) -> Double {
        let later = date.addingTimeInterval(horizonDays * 86_400)
        func future(_ evidence: Evidence?) -> Double {
            var b = belief
            b.decay(to: date)
            // Uses the real elapsed time, so that spacing counts.
            if let evidence { b = belief; b.observe(evidence, on: .practiced, at: date) }
            b.decay(to: later)
            return b.mastery(.unfamiliar)
        }
        var now = belief
        now.decay(to: date)
        let p = now.predictedSuccess(.practiced, help: help)
        return p * future(.success(help)) + (1 - p) * future(.error(help, atRememberedPlace: false)) - future(nil)
    }
}
