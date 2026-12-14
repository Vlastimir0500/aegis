import Foundation

/// What happened on one attempt at one step.
///
/// Response time is intentionally absent. Taking longer is never evidence of
/// not knowing.
public enum Evidence: Equatable, Codable, Sendable {
    /// The right action, with the given help already delivered.
    case success(AssistanceLevel)
    /// A wrong action. `atRememberedPlace` is true when the person tapped where
    /// the right control used to be in a layout they had practiced before.
    case error(AssistanceLevel, atRememberedPlace: Bool)
    /// The person stopped. Someone may stop because the phone rang, so this
    /// carries no information about skill.
    case abandoned
}

/// Whether the interface variation on screen has been practiced before.
public enum Familiarity: String, Codable, Sendable {
    case practiced
    case unfamiliar
}

/// Parameters of one learner hypothesis.
public struct LearnerParameters: Equatable, Codable, Sendable {
    /// Probability of learning from one unaided attempt.
    public var learn: Double
    /// Probability of a right action without the skill and without help.
    public var guess: Double
    /// Probability of a wrong action despite having the skill.
    public var slip: Double

    public init(learn: Double, guess: Double, slip: Double) {
        self.learn = learn
        self.guess = guess
        self.slip = slip
    }
}

/// Engine constants. All are design choices, not measurements of older adults.
/// `docs/BENCHMARKS.md` reports how sensitive outcomes are to them.
public struct TracingModel: Equatable, Codable, Sendable {
    /// Prior over (new, memorized, understood).
    public var prior = StateVector(new: 0.75, memorized: 0.10, understood: 0.15)

    /// Share of the remaining distance to certainty that each help level adds
    /// to the guess rate: g_h = g + (c_h - g)·lift_h. Level 3 shows the answer.
    public var guessLift: [Double] = [0, 0.45, 0.85, 1.0]
    /// Highest success probability that help alone can produce.
    public var assistedCeiling = 0.97
    /// Slip multiplier per help level.
    public var slipScale: [Double] = [1, 0.8, 0.5, 0.3]
    /// Learning multiplier per help level. Retrieving a step teaches more than
    /// watching it (the testing effect), so this decreases with help.
    public var learnScale: [Double] = [1, 0.85, 0.65, 0.45]

    /// Of the learning on a practiced layout, the share that is surface memory
    /// of that layout rather than understanding of the procedure.
    public var surfaceShare = 0.55
    /// Rate, relative to `learn`, at which surface memory turns into
    /// understanding on an unfamiliar layout, where comparison is possible.
    public var abstractionOnUnfamiliar = 1.2
    /// The same rate on a practiced layout.
    public var abstractionOnPracticed = 0.15

    /// Probability that a wrong tap lands on the remembered place, by state.
    public var perseveration = StateVector(new: 0.25, memorized: 0.75, understood: 0.25)

    /// Small chance per attempt that a skill is lost. Classic tracing has none,
    /// so after a long run of successes it can never change its mind.
    public var lapse = 0.01

    /// Half-life of understanding after first learning, in days.
    public var initialHalfLife = 7.0
    public var halfLifeRange: ClosedRange<Double> = 1...180
    /// Surface memory fades faster than understanding.
    public var memorizedHalfLifeRatio = 0.5

    /// Hypothesis grid. Mixing over it carries parameter uncertainty that a
    /// single "best guess" parameter set would hide.
    public var learnGrid = [0.08, 0.18, 0.32]
    public var guessGrid = [0.10, 0.20, 0.35]
    public var slipGrid = [0.04, 0.10, 0.20]

    public init() {}

    public static let standard = TracingModel()

    func guess(_ p: LearnerParameters, _ help: AssistanceLevel) -> Double {
        p.guess + (assistedCeiling - p.guess) * guessLift[help.rawValue]
    }

    func slip(_ p: LearnerParameters, _ help: AssistanceLevel) -> Double {
        // An error must always be at least twice as likely without the skill as
        // with it, whatever the help. Otherwise errors made after heavy help
        // stop being evidence, or even count in someone's favor.
        min(p.slip * slipScale[help.rawValue], 0.5 * (1 - guess(p, help)))
    }

    func learn(_ p: LearnerParameters, _ help: AssistanceLevel) -> Double {
        p.learn * learnScale[help.rawValue]
    }
}

/// Probabilities of the three hidden states. Always sums to one.
public struct StateVector: Equatable, Codable, Sendable {
    /// Neither the layout nor the procedure is known.
    public var new: Double
    /// Knows where to tap in practiced layouts only.
    public var memorized: Double
    /// Knows the procedure, so can act in any layout.
    public var understood: Double

    public init(new: Double, memorized: Double, understood: Double) {
        self.new = new
        self.memorized = memorized
        self.understood = understood
    }

    var sum: Double { new + memorized + understood }

    mutating func normalize(fallback: StateVector) {
        let s = sum
        guard s.isFinite, s > 0 else { self = fallback; return }
        new /= s
        memorized /= s
        understood /= s
    }
}

/// Everything the engine believes about one transferable skill.
///
/// Classic Bayesian Knowledge Tracing has two hidden states, learned or not.
/// That cannot tell "knows the button is bottom right" from "knows to check the
/// name before paying". This model has three states and only an unfamiliar
/// layout can separate the last two, which is why AEGIS varies its screens.
public struct SkillBelief: Equatable, Codable, Sendable {
    public struct Hypothesis: Equatable, Codable, Sendable {
        public var parameters: LearnerParameters
        public var weight: Double
        public var state: StateVector
    }

    public private(set) var hypotheses: [Hypothesis]
    public private(set) var model: TracingModel
    /// Attempts that carried information.
    public private(set) var observations = 0
    public private(set) var unaidedSuccessesPracticed = 0
    public private(set) var unaidedSuccessesUnfamiliar = 0
    public private(set) var halfLife: Double
    public private(set) var lastPracticed: Date?

    public init(model: TracingModel = .standard) {
        self.model = model
        halfLife = model.initialHalfLife
        var all: [Hypothesis] = []
        for l in model.learnGrid { for g in model.guessGrid { for s in model.slipGrid {
            all.append(.init(parameters: .init(learn: l, guess: g, slip: s), weight: 1, state: model.prior))
        }}}
        let uniform = 1 / Double(all.count)
        for i in all.indices { all[i].weight = uniform }
        hypotheses = all
    }

    // MARK: Reading the belief

    /// Posterior mean over the three states.
    public var state: StateVector {
        var m = StateVector(new: 0, memorized: 0, understood: 0)
        for h in hypotheses {
            m.new += h.weight * h.state.new
            m.memorized += h.weight * h.state.memorized
            m.understood += h.weight * h.state.understood
        }
        return m
    }

    /// Probability that the person has what this layout requires.
    public func mastery(_ f: Familiarity) -> Double {
        let s = state
        return (f == .practiced ? s.memorized + s.understood : s.understood).clamped(to: 0...1)
    }

    /// A cautious mastery estimate: the weighted quantile across hypotheses.
    /// With little evidence the hypotheses disagree and this sits well below
    /// the mean, so help is not withdrawn on a lucky streak.
    public func cautiousMastery(_ f: Familiarity, quantile: Double = 0.2) -> Double {
        let values = hypotheses
            .map { (f == .practiced ? $0.state.memorized + $0.state.understood : $0.state.understood, $0.weight) }
            .sorted { $0.0 < $1.0 }
        var mass = 0.0
        for (value, weight) in values {
            mass += weight
            if mass >= quantile { return value.clamped(to: 0...1) }
        }
        return (values.last?.0 ?? 0).clamped(to: 0...1)
    }

    /// Predicted chance of the right action with a given amount of help.
    public func predictedSuccess(_ f: Familiarity, help: AssistanceLevel = .independent) -> Double {
        hypotheses.reduce(0) { total, h in
            let ready = f == .practiced ? h.state.memorized + h.state.understood : h.state.understood
            return total + h.weight * (ready * (1 - model.slip(h.parameters, help))
                + (1 - ready) * model.guess(h.parameters, help))
        }.clamped(to: 0...1)
    }

    /// Independence has been shown, not merely inferred: two unaided successes
    /// on practiced layouts and one on a layout never seen before.
    public var hasShownTransfer: Bool {
        unaidedSuccessesPracticed >= 2 && unaidedSuccessesUnfamiliar >= 1
    }

    // MARK: Updating the belief

    public mutating func observe(_ evidence: Evidence, on familiarity: Familiarity, at date: Date? = nil) {
        guard evidence != .abandoned else { return }
        let elapsed = date.flatMap { now in lastPracticed.map { now.timeIntervalSince($0) / 86_400 } }
        if let date { decay(to: date) }

        let help: AssistanceLevel
        switch evidence {
        case .success(let h), .error(let h, _): help = h
        case .abandoned: return
        }

        var total = 0.0
        var impossible: [Int] = []
        for i in hypotheses.indices {
            let p = hypotheses[i].parameters
            let g = model.guess(p, help), s = model.slip(p, help)
            let memorizedIsReady = familiarity == .practiced
            var like: StateVector
            switch evidence {
            case .success:
                like = .init(new: g, memorized: memorizedIsReady ? 1 - s : g, understood: 1 - s)
            case .error(_, let rememberedPlace):
                like = .init(new: 1 - g, memorized: memorizedIsReady ? s : 1 - g, understood: s)
                // Reaching for the old place on a new layout points to surface
                // memory. The opposite is deliberately not used: an error
                // somewhere else must never be credited as understanding. After
                // visual help the old place no longer says anything either.
                if familiarity == .unfamiliar, rememberedPlace, help <= .spoken {
                    let q = model.perseveration
                    like.new *= q.new
                    like.memorized *= q.memorized
                    like.understood *= q.understood
                }
            case .abandoned:
                continue
            }
            let old = hypotheses[i].state
            var post = StateVector(new: old.new * like.new, memorized: old.memorized * like.memorized,
                                   understood: old.understood * like.understood)
            let marginal = post.sum
            // A custom hypothesis can assign zero probability to the event.
            // Keep its prior state until we know whether any update is defined.
            guard marginal.isFinite, marginal > 0 else {
                impossible.append(i)
                continue
            }
            post.normalize(fallback: old)
            hypotheses[i].weight *= marginal
            hypotheses[i].state = learned(post, rate: model.learn(p, help), on: familiarity)
            total += hypotheses[i].weight
        }
        // Keep every hypothesis alive so a surprising later run can revive it.
        let floor = 1e-6
        guard total.isFinite, total > 0 else { return }
        for i in impossible { hypotheses[i].weight = 0 }
        for i in hypotheses.indices { hypotheses[i].weight = max(hypotheses[i].weight / total, floor) }
        let s = hypotheses.reduce(0) { $0 + $1.weight }
        for i in hypotheses.indices { hypotheses[i].weight /= s }

        observations += 1
        updateHalfLife(evidence, elapsedDays: elapsed)
        if case .success(.independent) = evidence {
            if familiarity == .practiced { unaidedSuccessesPracticed += 1 } else { unaidedSuccessesUnfamiliar += 1 }
        }
    }

    private func learned(_ s: StateVector, rate t: Double, on f: Familiarity) -> StateVector {
        let toMemory = t * model.surfaceShare
        let toUnderstanding = t * (1 - model.surfaceShare)
        let lift = min(1, t * (f == .unfamiliar ? model.abstractionOnUnfamiliar : model.abstractionOnPracticed))
        let m = s.memorized * (1 - lift) + s.new * toMemory
        let u = s.understood + s.memorized * lift + s.new * toUnderstanding
        let keep = 1 - model.lapse
        return StateVector(new: max(0, 1 - (m + u) * keep), memorized: m * keep, understood: u * keep)
    }

    /// Retrieval after a gap strengthens memory more than immediate repetition
    /// (the spacing effect). A lapse after a gap shortens the estimate.
    private mutating func updateHalfLife(_ evidence: Evidence, elapsedDays: Double?) {
        guard let days = elapsedDays, days > 0 else { return }
        let spacing = min(1, days / halfLife)
        switch evidence {
        case .success(.independent): halfLife *= 1 + spacing
        case .error: halfLife *= 1 - 0.3 * spacing
        default: break
        }
        halfLife = halfLife.clamped(to: model.halfLifeRange)
    }

    /// Preview the current belief for planning. Keep the original practice
    /// date intact so that a later observation sees the whole retrieval gap.
    public func projected(to date: Date) -> Self {
        var preview = self
        preview.decay(to: date)
        return preview
    }

    /// Advances the date used by subsequent observations. Use projected(to:)
    /// to read the estimate without moving that date. Exponential with a
    /// fixed target, so decaying by a then b equals decaying by a + b.
    /// A clock that runs backwards changes nothing.
    public mutating func decay(to date: Date) {
        defer { lastPracticed = max(lastPracticed ?? date, date) }
        guard let last = lastPracticed else { return }
        let days = date.timeIntervalSince(last) / 86_400
        guard days > 0 else { return }
        let keepU = exp2(-days / halfLife)
        let keepM = exp2(-days / (halfLife * model.memorizedHalfLifeRatio))
        for i in hypotheses.indices {
            var s = hypotheses[i].state
            // Never let time alone raise an estimate that is below the prior.
            let floorU = min(s.understood, model.prior.understood)
            let floorM = min(s.memorized, model.prior.memorized)
            s.understood = floorU + (s.understood - floorU) * keepU
            s.memorized = floorM + (s.memorized - floorM) * keepM
            s.new = max(0, 1 - s.understood - s.memorized)
            hypotheses[i].state = s
        }
    }
}
