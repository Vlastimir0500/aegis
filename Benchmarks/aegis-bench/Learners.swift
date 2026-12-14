import AEGISCore
import Foundation

/// Assumptions about learning that the engine cannot know and that decide who
/// wins. They are swept in the sensitivity analysis rather than hidden.
struct World: Codable, Sendable {
    /// Learning from a fully demonstrated step, relative to an unaided one.
    /// Below 1 is the testing effect; 1 means watching teaches as much as doing.
    var watching = 0.6
    /// Learning from a step with an error, relative to a correct one.
    var errorLearning = 0.6

    func gain(help: AssistanceLevel, correct: Bool) -> Double {
        (1 + (watching - 1) * Double(help.rawValue) / 3) * (correct ? 1 : errorLearning)
    }
}

/// A synthetic learner for one skill. Layout 0 is practiced first.
/// These are software test inputs, not models of any real person.
protocol SimulatedLearner {
    /// True chance of an unaided right action now.
    func ability(layout: Int) -> Double
    mutating func practice(layout: Int, gain: Double)
    mutating func pass(days: Double)
    mutating func nextAttempt(_ r: inout SeededGenerator)
}

enum Family: String, CaseIterable, Codable, Sendable {
    /// Same structure as the engine, but continuous individual parameters.
    case matched
    /// Power-law activation memory, in the style of ACT-R.
    case activation
    /// Logistic growth with fatigue and good and bad days.
    case logistic
    /// Activation memory that stores layouts well and procedures poorly.
    case memorizer
    /// Activation memory with bursts of inattention.
    case erratic

    func make(_ r: inout SeededGenerator) -> any SimulatedLearner {
        switch self {
        case .matched: TracingLearner(&r)
        case .activation: ActivationLearner(&r, general: 0.55 + 0.35 * r.unit(), bursts: 0)
        case .logistic: LogisticLearner(&r)
        case .memorizer: ActivationLearner(&r, general: 0.08 + 0.12 * r.unit(), bursts: 0)
        case .erratic: ActivationLearner(&r, general: 0.55 + 0.35 * r.unit(), bursts: 0.06)
        }
    }
}

/// Hidden discrete states, sampled (not expected) transitions.
struct TracingLearner: SimulatedLearner {
    var understood: Bool
    var memorized: Set<Int> = []
    let learn, guess, slip, forget: Double
    private var dice: SeededGenerator

    init(_ r: inout SeededGenerator) {
        learn = 0.06 + 0.30 * r.unit()
        guess = 0.08 + 0.30 * r.unit()
        slip = 0.02 + 0.18 * r.unit()
        forget = 0.01 + 0.08 * r.unit()
        understood = r.unit() < 0.15
        dice = SeededGenerator(seed: r.next())
    }

    func ability(layout: Int) -> Double { understood || memorized.contains(layout) ? 1 - slip : guess }

    mutating func practice(layout: Int, gain: Double) {
        guard !understood else { return }
        if dice.unit() < learn * gain * 0.45 { understood = true }
        if dice.unit() < learn * gain * 0.55 * 2 { memorized.insert(layout) }
    }

    mutating func pass(days: Double) {
        if dice.unit() < 1 - exp(-forget * days) { understood = false }
        memorized = Set(memorized.sorted().filter { _ in dice.unit() >= 1 - exp(-2 * forget * days) })
    }

    mutating func nextAttempt(_ r: inout SeededGenerator) {}
}

/// Memory traces decay as a power of time; ability is a smooth function of
/// total activation. No discrete "learned" state exists anywhere.
struct ActivationLearner: SimulatedLearner {
    private struct Trace { var time: Double; var strength: Double }
    private var general: [Trace] = []
    private var local: [Int: [Trace]] = [:]
    private var clock = 0.0
    private var burst = 0
    let generalShare, decay, threshold, noise, guess, slip, bursts: Double

    init(_ r: inout SeededGenerator, general: Double, bursts: Double) {
        generalShare = general
        self.bursts = bursts
        decay = 0.25 + 0.25 * r.unit()
        threshold = r.normal(mean: -1.1, sd: 0.5)
        noise = 0.35 + 0.35 * r.unit()
        guess = 0.10 + 0.22 * r.unit()
        slip = 0.02 + 0.10 * r.unit()
    }

    private func sum(_ t: [Trace], _ scale: Double) -> Double {
        t.reduce(0) { $0 + scale * $1.strength * pow(clock - $1.time + 0.05, -decay) }
    }

    func ability(layout: Int) -> Double {
        guard burst == 0 else { return guess }
        let total = sum(general, generalShare) + sum(local[layout] ?? [], 1 - generalShare)
        guard total > 0 else { return guess }
        return guess + (1 - guess - slip) / (1 + exp(-(log(total) - threshold - 1.6) / noise))
    }

    mutating func practice(layout: Int, gain: Double) {
        general.append(.init(time: clock, strength: gain))
        local[layout, default: []].append(.init(time: clock, strength: gain))
        clock += 0.02
    }

    mutating func pass(days: Double) { clock += days }

    mutating func nextAttempt(_ r: inout SeededGenerator) {
        if burst > 0 { burst -= 1 } else if bursts > 0, r.unit() < bursts { burst = 3 }
    }
}

/// Log-odds grow with practice, sag with fatigue, and wander day to day.
struct LogisticLearner: SimulatedLearner {
    private var shared: Double
    private var local: [Int: Double] = [:]
    private var fatigue = 0.0
    private var mood = 0.0
    private var dice: SeededGenerator
    let rate, loss, share, tire: Double

    init(_ r: inout SeededGenerator) {
        shared = r.normal(mean: -1.2, sd: 0.8)
        rate = 0.15 + 0.45 * r.unit()
        loss = 0.01 + 0.05 * r.unit()
        share = 0.35 + 0.45 * r.unit()
        tire = 0.04 * r.unit()
        mood = r.normal(sd: 0.35)
        dice = SeededGenerator(seed: r.next())
    }

    func ability(layout: Int) -> Double {
        1 / (1 + exp(-(min(shared, 4) + min(local[layout] ?? 0, 3) + mood - fatigue)))
    }

    mutating func practice(layout: Int, gain: Double) {
        shared += rate * gain * share
        local[layout, default: 0] += rate * gain * (1 - share)
        fatigue += tire
    }

    mutating func pass(days: Double) {
        shared -= (shared + 1.2) * (1 - exp(-loss * days))
        for k in local.keys.sorted() { local[k]! *= exp(-2 * loss * days) }
        if days >= 0.5 {
            fatigue = 0
            mood = 0.5 * mood + dice.normal(sd: 0.3)
        }
    }

    mutating func nextAttempt(_ r: inout SeededGenerator) {}
}
