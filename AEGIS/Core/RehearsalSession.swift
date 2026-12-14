import Foundation

/// Everything AEGIS remembers about one person's practice.
public struct Learner: Equatable, Codable, Sendable {
    public var beliefs: [SkillID: SkillBelief] = [:]
    public var policies: [SkillID: ScaffoldingPolicy] = [:]
    public var pace = PaceModel()
    public var motor = MotorModel()
    public var detection = DetectionScore()
    public var records: [TaskRecord] = []
    /// Scenario variations already completed, oldest first.
    public var practiced: [ScenarioID: [Variation]] = [:]
    /// Screens on which each skill has been used.
    var contexts: [SkillID: Set<String>] = [:]

    public init() {}

    public func belief(_ s: SkillID) -> SkillBelief { beliefs[s] ?? SkillBelief() }

    /// The first layout in which someone meets a skill is their practice layout.
    /// Any other layout is unfamiliar until they have been through it once.
    public func familiarity(of skill: SkillID, scenario: ScenarioID, variation: Variation) -> Familiarity {
        guard let seen = contexts[skill], !seen.isEmpty else { return .practiced }
        return seen.contains(Self.context(scenario, variation)) ? .practiced : .unfamiliar
    }

    mutating func noteContext(_ skill: SkillID, _ scenario: ScenarioID, _ variation: Variation) {
        contexts[skill, default: []].insert(Self.context(scenario, variation))
    }

    private static func context(_ s: ScenarioID, _ v: Variation) -> String { s.rawValue + "/" + v.key }

    public func independence(_ s: ScenarioID? = nil) -> IndependenceIndex.Summary {
        IndependenceIndex.summarize(s == nil ? records : records.filter { $0.scenario == s })
    }

    /// The variation to practice next.
    public func nextVariation(for s: ScenarioID, at date: Date, seed: UInt64) -> Variation {
        let skills = Set(ScenarioLibrary.make(s).steps.map(\.skill))
        let now = skills.sorted { $0.rawValue < $1.rawValue }.map { belief($0).projected(to: date) }
        let n = Double(max(1, now.count))
        return VariationPlanner.next(
            practiced: practiced[s] ?? [],
            practicedMastery: now.reduce(0) { $0 + $1.mastery(.practiced) } / n,
            understanding: now.reduce(0) { $0 + $1.mastery(.unfamiliar) } / n,
            seed: seed)
    }
}

extension Learner {
    /// The rehearsal left longest, starting with any never tried. In simulation
    /// this nearly matched a planner built on the skill model, with fewer errors,
    /// and usually beat practicing the weakest skill first (docs/BENCHMARKS.md).
    public var suggestion: ScenarioID {
        ScenarioID.allCases.enumerated().min { a, b in
            let x = lastFinished(a.element), y = lastFinished(b.element)
            return x == y ? a.offset < b.offset : x < y
        }?.element ?? .sendMoney
    }

    private func lastFinished(_ s: ScenarioID) -> Date {
        records.last { $0.scenario == s && $0.outcome != .stopped }?.date ?? .distantPast
    }
}

/// A decision the engine made about help, kept so that it can be explained.
public struct HelpChange: Equatable, Sendable {
    public let skill: SkillID
    public let from, to: AssistanceLevel
    public var isSteppingBack: Bool { to < from }

    /// Why, in plain words. Help steps back only when even a cautious estimate
    /// is high enough, and returns after repeated slips or a low estimate.
    public var reason: String {
        if !isSteppingBack { return "This was tricky before, so I stayed closer." }
        return to == .independent ? "You have shown you can do this, so I left it to you." : "You have been doing this well, so I gave you more room."
    }
}

/// One run through one rehearsal, as a pure state machine. It holds no clock,
/// speaks no words, and draws nothing: the interface passes in taps and time.
public struct RehearsalSession: Sendable {
    public enum Response: Equatable, Sendable {
        case advanced
        case finished
        /// Not the goal. Nothing is lost; the text explains calmly.
        case tryAgain(String)
        case ignored
    }

    public let rehearsal: Rehearsal
    public private(set) var learner: Learner
    public private(set) var stepIndex = 0
    public private(set) var plan: AssistancePlan
    /// Help actually given at this step so far.
    public private(set) var delivered = AssistanceLevel.independent
    public private(set) var isOfferingHint = false
    public private(set) var entry = ""
    public private(set) var records: [StepRecord] = []
    public private(set) var outcome: TaskOutcome?
    /// Planned level at each step reached, for showing how help changed.
    public private(set) var plannedLevels: [AssistanceLevel] = []
    /// What changed for each skill since this session began or, for a skill
    /// that is new, since its first step.
    public private(set) var helpChanges: [HelpChange] = []
    /// False when this scenario has been practiced, but never in this layout.
    public let isPracticedLayout: Bool

    private var familiarity: Familiarity = .practiced
    /// Opening a screen alone must not withdraw help or consume a spacing gap.
    private var pendingPolicy = ScaffoldingPolicy()
    private var errors = 0
    private var evidenceRecorded = false
    private var stepStart: TimeInterval
    private var lastActivity: TimeInterval
    private let paceMultiplier: Double
    private let opening: Opening
    private let date: Date
    private let previousLayout: Rehearsal?
    private let daysSinceLast: Double?

    /// - Parameters:
    ///   - now: a monotonic time in seconds, from any origin.
    ///   - date: the calendar date, for spacing and forgetting.
    ///   - only: ids of the steps to keep, for a short rehearsal.
    public init(_ scenario: ScenarioID, variation: Variation, learner: Learner, now: TimeInterval, date: Date,
                paceMultiplier: Double = 1, opening: Opening = .showMeFirst, only: Set<String>? = nil) {
        var whole = ScenarioLibrary.make(scenario, variation)
        if let only {
            let kept = whole.steps.filter { only.contains($0.id) }
            if !kept.isEmpty { whole.steps = kept }
        }
        rehearsal = whole
        self.opening = opening
        self.learner = learner
        self.date = date
        self.paceMultiplier = paceMultiplier
        stepStart = now
        lastActivity = now
        let history = learner.practiced[scenario] ?? []
        isPracticedLayout = history.isEmpty || history.contains(variation)
        previousLayout = history.last.map { ScenarioLibrary.make(scenario, $0) }
        daysSinceLast = learner.records.last { $0.scenario == scenario }
            .map { max(0, date.timeIntervalSince($0.date) / 86_400) }
        plan = .init(level: .demonstration, deliverAfter: nil, offerAfter: 10)
        beginStep(now)
    }

    public var step: Step { rehearsal.steps[stepIndex] }
    public var isFinished: Bool { outcome != nil }

    /// A skill may be used twice in one rehearsal. Only the overall change counts.
    private mutating func noteChange(of skill: SkillID, from: AssistanceLevel, to: AssistanceLevel) {
        let first = helpChanges.firstIndex { $0.skill == skill }
        let start = first.map { helpChanges[$0].from } ?? from
        if let first { helpChanges.remove(at: first) }
        if start != to { helpChanges.append(.init(skill: skill, from: start, to: to)) }
    }

    private mutating func beginStep(_ now: TimeInterval) {
        let s = step
        familiarity = learner.familiarity(of: s.skill, scenario: rehearsal.scenario, variation: rehearsal.variation)
        let belief = learner.belief(s.skill).projected(to: date)
        pendingPolicy = learner.policies[s.skill] ?? ScaffoldingPolicy()
        let before = pendingPolicy.track(familiarity).level
        let level = pendingPolicy.nextLevel(for: belief, on: familiarity, stakes: s.stakes)
        plan = ScaffoldingPolicy.plan(level: level, pace: learner.pace, paceMultiplier: paceMultiplier,
                                      successesInARow: pendingPolicy.track(familiarity).successesInARow,
                                      opening: opening)
        plannedLevels.append(level)
        if let before { noteChange(of: s.skill, from: before, to: level) }
        delivered = .independent
        isOfferingHint = false
        entry = ""
        errors = 0
        evidenceRecorded = false
        stepStart = now
        lastActivity = now
    }

    /// Reports the passage of time. Returns a level when help should be given now.
    @discardableResult
    public mutating func tick(_ now: TimeInterval) -> AssistanceLevel? {
        guard !isFinished else { return nil }
        let quiet = now - lastActivity
        if let after = plan.deliverAfter, delivered < plan.level, quiet >= after {
            delivered = plan.level
            noteActivity(now)
            return delivered
        }
        if delivered < .demonstration, quiet >= plan.offerAfter { isOfferingHint = true }
        return nil
    }

    /// Restarts waiting, for example after the app returns to the foreground or
    /// after spoken guidance ends. Time away is never counted against anyone.
    public mutating func noteActivity(_ now: TimeInterval) {
        lastActivity = now
        isOfferingHint = false
    }

    /// The person asked for help. Always granted, one level at a time.
    @discardableResult
    public mutating func requestHelp(_ now: TimeInterval) -> AssistanceLevel {
        guard !isFinished else { return delivered }
        delivered = delivered.more
        noteActivity(now)
        return delivered
    }

    /// Where a touch landed on its target. Used only to suggest larger targets.
    public mutating func recordTouch(_ t: TouchOffset) {
        guard !isFinished else { return }
        learner.motor.record(t)
    }

    public mutating func type(_ digit: Int, _ now: TimeInterval) {
        guard !isFinished, step.kind == .keypad, (0...9).contains(digit), entry.count < 5,
              !(entry.isEmpty && digit == 0) else { return }
        entry.append(String(digit))
        noteActivity(now)
    }

    public mutating func erase(_ now: TimeInterval) {
        guard !isFinished, step.kind == .keypad else { return }
        if !entry.isEmpty { entry.removeLast() }
        noteActivity(now)
    }

    public var entryNeedsErasing: Bool { step.amount.map { !String($0).hasPrefix(entry) } ?? false }

    /// Next key to highlight while entering an amount. `nil` means the amount is
    /// complete, or needs erasing first (`entryNeedsErasing`).
    public var nextDigit: Int? {
        guard let amount = step.amount, !entryNeedsErasing else { return nil }
        return String(amount).dropFirst(entry.count).first?.wholeNumberValue
    }

    public mutating func choose(_ id: String, _ now: TimeInterval) -> Response {
        guard !isFinished, let slot = step.controls.firstIndex(where: { $0.id == id }) else { return .ignored }
        let control = step.controls[slot]
        let right = control.isGoal && (step.amount.map { String($0) == entry } ?? true)

        if !evidenceRecorded {
            // Only the first action at a step is evidence. Later ones follow a
            // correction, so they say more about the correction than the skill.
            record(right ? .success(delivered) : .error(delivered, atRememberedPlace: isRememberedPlace(slot)))
            if right, delivered == .independent { learner.pace.record(seconds: now - stepStart) }
        }
        guard right else {
            errors += 1
            delivered = max(delivered.more, plan.level)
            noteActivity(now)
            return .tryAgain(control.correction)
        }
        close(finished: true)
        if stepIndex + 1 < rehearsal.steps.count {
            stepIndex += 1
            beginStep(now)
            return .advanced
        }
        finish(.completed)
        return .finished
    }

    /// Stopping is always allowed and says nothing about skill.
    public mutating func stop() {
        guard !isFinished else { return }
        if !evidenceRecorded { record(.abandoned) }
        close(finished: false)
        for s in rehearsal.steps.dropFirst(stepIndex + 1) {
            records.append(.init(skill: s.skill, stakes: s.stakes, help: .independent, errors: 0, finished: false))
        }
        finish(.stopped)
    }

    private mutating func record(_ e: Evidence) {
        evidenceRecorded = true
        guard e != .abandoned else { return }
        learner.beliefs[step.skill, default: SkillBelief()].observe(e, on: familiarity, at: date)
        var isError = false
        if case .error = e { isError = true }
        pendingPolicy.recordAttempt(on: familiarity, error: isError)
        learner.policies[step.skill] = pendingPolicy
    }

    private mutating func close(finished: Bool) {
        records.append(.init(skill: step.skill, stakes: step.stakes, help: delivered, errors: errors, finished: finished))
    }

    private mutating func finish(_ o: TaskOutcome) {
        outcome = o
        isOfferingHint = false
        learner.records.append(TaskRecord(
            scenario: rehearsal.scenario, variationKey: rehearsal.variation.key,
            familiarity: isPracticedLayout ? .practiced : .unfamiliar, outcome: o, steps: records,
            date: date, daysSinceLast: daysSinceLast))
        guard o == .completed else { return }
        for s in rehearsal.steps { learner.noteContext(s.skill, rehearsal.scenario, rehearsal.variation) }
        var seen = learner.practiced[rehearsal.scenario] ?? []
        seen.removeAll { $0 == rehearsal.variation }
        seen.append(rehearsal.variation)
        learner.practiced[rehearsal.scenario] = seen
    }

    /// True when the tapped slot is where this step's goal was in the layout
    /// practiced last, and the goal has since moved.
    private func isRememberedPlace(_ slot: Int) -> Bool {
        guard let old = previousLayout?.steps.first(where: { $0.id == step.id }),
              old.controls.count == step.controls.count,
              let oldSlot = old.goalSlot, oldSlot != step.goalSlot else { return false }
        return slot == oldSlot
    }
}
