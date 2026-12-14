import Foundation

/// What AEGIS intends to do at a step, before the person acts.
public struct AssistancePlan: Equatable, Codable, Sendable {
    public var level: AssistanceLevel
    /// Quiet time before help is delivered. `nil` means help is never delivered
    /// uninvited; a discreet offer appears after `offerAfter` instead.
    public var deliverAfter: TimeInterval?
    /// When to show a "Would you like a hint?" offer that can be ignored.
    public var offerAfter: TimeInterval

    public init(level: AssistanceLevel, deliverAfter: TimeInterval?, offerAfter: TimeInterval) {
        self.level = level
        self.deliverAfter = deliverAfter
        self.offerAfter = offerAfter
    }
}

/// How someone likes to begin. A preference, never an assessment.
public enum Opening: String, Codable, CaseIterable, Sendable {
    /// Help arrives at once while a step is new.
    case showMeFirst
    /// Help waits for nearly all of the person's own usual time.
    case letMeTryFirst
}

/// Learns how long this person usually takes, so that help waits for them.
/// Used for timing only. It never influences the mastery estimate.
public struct PaceModel: Equatable, Codable, Sendable {
    private var meanLog = log(6.0)
    private var varianceLog = 0.25
    private var count = 0.0

    public init() {}

    public mutating func record(seconds: TimeInterval) {
        // Ten minutes usually means the phone was put down, not deliberation.
        guard seconds.isFinite, seconds > 0, seconds < 600 else { return }
        let x = log(seconds)
        count += 1
        // The starting values count as three observations; memory is ~20 steps.
        let rate = 1 / min(count + 3, 20)
        let delta = x - meanLog
        meanLog += rate * delta
        varianceLog = (1 - rate) * (varianceLog + rate * delta * delta)
    }

    /// About the 90th percentile of this person's own response times.
    public var patience: TimeInterval {
        exp(meanLog + 1.28 * varianceLog.squareRoot()).clamped(to: 4...60)
    }
}

/// Chooses the least help likely to be enough, per skill.
///
/// Four rules keep it calm and responsive:
/// 1. Hysteresis. Withdrawing help needs more certainty than restoring it.
/// 2. One step at a time when withdrawing.
/// 3. Back-off. Each time a withdrawal has to be undone, the next one needs
///    more evidence, which bounds how often the level can flip.
/// 4. Two errors in a row always bring back one level of help, whatever the
///    estimate says. A model should not need convincing that someone is stuck.
public struct ScaffoldingPolicy: Equatable, Codable, Sendable {
    public struct Settings: Equatable, Codable, Sendable {
        // Calibrated by `aegis-bench calibrate` on simulated learners, under a
        // rule fixed beforehand. They are starting values, not findings.
        /// Cautious mastery needed to move down to levels 0, 1, 2.
        public var fadeTo: [Double] = [0.62, 0.42, 0.30]
        /// Expected mastery below which levels 0, 1, 2 give way to more help.
        public var restoreFrom: [Double] = [0.44, 0.24, 0.14]
        /// Cautious mastery needed for independence where mistakes are costly, or
        /// on an unfamiliar layout, where surface memory can mislead.
        /// Calibration alone would remove this margin. It stays because a real
        /// payment error costs more than the simulation can express.
        public var fadeToIndependentWithCare = 0.74
        /// Extra certainty demanded after each undone withdrawal.
        public var backoff = 0.03
        public var maximumBackoff = 0.12
        /// Attempts at a level before help may be withdrawn again.
        public var minimumDwell = 1
        public init() {}
        public static let standard = Settings()
    }

    /// Remembered separately for practiced and unfamiliar layouts: meeting a
    /// new layout is not a failure and must not disturb the practiced one.
    public struct Track: Equatable, Codable, Sendable {
        public internal(set) var level: AssistanceLevel?
        public internal(set) var dwell = 0
        public internal(set) var undoneWithdrawals = 0
        public internal(set) var errorsInARow = 0
        public internal(set) var successesInARow = 0
        var lastMoveWasWithdrawal = false
        public init() {}
    }

    public var settings: Settings
    public private(set) var practiced = Track()
    public private(set) var unfamiliar = Track()

    public init(settings: Settings = .standard) { self.settings = settings }

    public func track(_ f: Familiarity) -> Track { f == .practiced ? practiced : unfamiliar }

    /// Chooses the level for the next attempt. Call once per attempt.
    public mutating func nextLevel(for belief: SkillBelief, on f: Familiarity, stakes: Stakes) -> AssistanceLevel {
        var t = track(f)
        defer { if f == .practiced { practiced = t } else { unfamiliar = t } }

        let cautious = belief.cautiousMastery(f)
        let expected = belief.mastery(f)
        let margin = min(Double(t.undoneWithdrawals) * settings.backoff, settings.maximumBackoff)

        guard let current = t.level else {
            // First meeting: start from what is already known about the skill.
            var level = AssistanceLevel.demonstration
            while level > .independent, cautious >= threshold(toReach: level.less, stakes, f) { level = level.less }
            t.level = level
            t.dwell = 0
            return level
        }

        if current < .demonstration, t.errorsInARow >= 2 || expected < settings.restoreFrom[current.rawValue] {
            if t.lastMoveWasWithdrawal { t.undoneWithdrawals += 1 }
            t.level = current.more
            t.dwell = 0
            t.errorsInARow = 0
            t.lastMoveWasWithdrawal = false
        } else if current > .independent, t.dwell >= settings.minimumDwell, t.errorsInARow == 0,
                  cautious >= min(threshold(toReach: current.less, stakes, f) + margin, 0.97) {
            t.level = current.less
            t.dwell = 0
            t.lastMoveWasWithdrawal = true
        }
        return t.level ?? current
    }

    public mutating func recordAttempt(on f: Familiarity, error: Bool) {
        var t = track(f)
        t.dwell += 1
        t.errorsInARow = error ? t.errorsInARow + 1 : 0
        t.successesInARow = error ? 0 : t.successesInARow + 1
        if f == .practiced { practiced = t } else { unfamiliar = t }
    }

    private func threshold(toReach level: AssistanceLevel, _ stakes: Stakes, _ f: Familiarity) -> Double {
        level == .independent && (stakes == .high || f == .unfamiliar)
            ? max(settings.fadeToIndependentWithCare, settings.fadeTo[0])
            : settings.fadeTo[level.rawValue]
    }

    /// Turns a level into timing. Less help waits longer, and every success
    /// stretches the wait (progressive time delay). Without that, heavy help
    /// would always arrive first and nobody could show they no longer need it.
    /// The stretch stops at `stretchLimit` of the person's own patience, because
    /// waiting longer mostly produced avoidable errors in simulation.
    public static func plan(level: AssistanceLevel, pace: PaceModel, paceMultiplier: Double = 1,
                            successesInARow: Int = 0, stretchLimit: Double = 0.3,
                            opening: Opening = .showMeFirst) -> AssistancePlan {
        let patience = (pace.patience * paceMultiplier.clamped(to: 0.5...4)).clamped(to: 4...120)
        let base: Double
        switch level {
        case .independent: return .init(level: level, deliverAfter: nil, offerAfter: patience)
        case .spoken: base = patience * 0.6
        case .highlight: base = min(patience * 0.25, 4)
        case .demonstration: base = 0.8
        }
        if opening == .letMeTryFirst { return .init(level: level, deliverAfter: 0.9 * patience, offerAfter: patience) }
        let wait = max(base, min(base + 0.2 * patience * Double(max(0, successesInARow)), stretchLimit * patience))
        return .init(level: level, deliverAfter: wait, offerAfter: patience)
    }
}
