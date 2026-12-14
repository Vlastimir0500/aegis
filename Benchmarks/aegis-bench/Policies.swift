import AEGISCore
import Foundation

/// A rule for how much help to give at one step, under test.
protocol HelpPolicy {
    /// Level to plan, and seconds to wait before delivering it (`nil`: never).
    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?)
    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at: Date)
    /// Predicted unaided success, for policies that keep an estimate.
    func prediction(unfamiliar: Bool, at date: Date) -> Double?
}

extension HelpPolicy { func prediction(unfamiliar: Bool, at date: Date) -> Double? { nil } }

struct Aegis: HelpPolicy {
    var belief: SkillBelief
    var policy: ScaffoldingPolicy
    var pace = PaceModel()
    var helpCountsAsFailure = false
    var waitsForPerson = true
    var stretchesWait = true
    var stretchLimit = 0.3

    init(model: TracingModel = .standard, settings: ScaffoldingPolicy.Settings = .standard) {
        belief = SkillBelief(model: model)
        policy = ScaffoldingPolicy(settings: settings)
    }

    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?) {
        let level = policy.nextLevel(for: belief.projected(to: date), on: unfamiliar ? .unfamiliar : .practiced, stakes: stakes)
        let streak = stretchesWait ? policy.track(unfamiliar ? .unfamiliar : .practiced).successesInARow : 0
        let p = ScaffoldingPolicy.plan(level: level, pace: pace, successesInARow: streak, stretchLimit: stretchLimit)
        return (level, waitsForPerson ? p.deliverAfter : (level == .independent ? nil : 0))
    }

    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at date: Date) {
        var seen = e
        if helpCountsAsFailure, case .success(let h) = e, h > .independent { seen = .error(.independent, atRememberedPlace: false) }
        let f: Familiarity = unfamiliar ? .unfamiliar : .practiced
        belief.observe(seen, on: f, at: date)
        var isError = false
        if case .error = seen { isError = true }
        policy.recordAttempt(on: f, error: isError)
        if e == .success(.independent) { pace.record(seconds: seconds) }
    }

    func prediction(unfamiliar: Bool, at date: Date) -> Double? { belief.projected(to: date).predictedSuccess(unfamiliar ? .unfamiliar : .practiced) }
}

/// Section 8 of the original report, as written.
struct OriginalReport: HelpPolicy {
    var p = 0.2

    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?) {
        var level: AssistanceLevel = p < 0.30 ? .demonstration : p < 0.55 ? .highlight : p < 0.80 ? .spoken : .independent
        if stakes == .high, p <= 0.9 { level = max(level, .spoken) }
        return (level, level == .independent ? nil : 2 + 6 * p)
    }

    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at: Date) {
        let right = e == .success(.independent)
        let post = right ? p * 0.9 / (p * 0.9 + (1 - p) * 0.15) : p * 0.1 / (p * 0.1 + (1 - p) * 0.85)
        p = post + (1 - post) * 0.15
    }

    func prediction(unfamiliar: Bool, at date: Date) -> Double? { p * 0.9 + (1 - p) * 0.15 }
}

struct FixedHelp: HelpPolicy {
    var level: AssistanceLevel
    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?) { (level, level == .independent ? nil : 0) }
    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at: Date) {}
}

/// Help removed on a timetable, whatever the person does.
struct TimetableFade: HelpPolicy {
    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?) {
        let l = AssistanceLevel(rawValue: max(0, 3 - run / 2))!
        return (l, l == .independent ? nil : 0)
    }
    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at: Date) {}
}

/// Down one after two right in a row, up one after any error.
struct Staircase: HelpPolicy {
    var level = AssistanceLevel.demonstration
    var streak = 0
    var average = 0.3
    mutating func plan(run: Int, unfamiliar: Bool, stakes: Stakes, at date: Date) -> (AssistanceLevel, Double?) { (level, level == .independent ? nil : 0) }
    mutating func learn(_ e: Evidence, unfamiliar: Bool, seconds: Double, at: Date) {
        switch e {
        case .success(let h):
            streak += 1
            if streak >= 2 { level = level.less; streak = 0 }
            if h == .independent { average += 0.3 * (1 - average) }
        case .error: level = level.more; streak = 0; average -= 0.3 * average
        case .abandoned: break
        }
    }
    func prediction(unfamiliar: Bool, at date: Date) -> Double? { average }
}

/// Estimators compared on identical observations.
struct RunningAverage {
    var value = 0.3
    mutating func learn(_ e: Evidence) {
        switch e {
        case .success(.independent): value += 0.3 * (1 - value)
        case .error: value -= 0.3 * value
        default: break
        }
    }
}

struct Arm: Sendable {
    var name: String
    var make: @Sendable () -> any HelpPolicy

    static let main: [Arm] = [
        Arm(name: "AEGIS adaptive") { Aegis() },
        Arm(name: "Original report policy") { OriginalReport() },
        Arm(name: "Fixed highlight") { FixedHelp(level: .highlight) },
        Arm(name: "Step-by-step tutorial") { FixedHelp(level: .demonstration) },
        Arm(name: "Rehearsal without help") { FixedHelp(level: .independent) },
        Arm(name: "Timetable fading") { TimetableFade() },
        Arm(name: "Two-in-a-row staircase") { Staircase() },
    ]

    static let ablations: [Arm] = [
        Arm(name: "AEGIS adaptive") { Aegis() },
        Arm(name: "– help counts as failure") { var a = Aegis(); a.helpCountsAsFailure = true; return a },
        Arm(name: "– single parameter set") {
            var m = TracingModel(); m.learnGrid = [0.18]; m.guessGrid = [0.20]; m.slipGrid = [0.10]
            return Aegis(model: m)
        },
        Arm(name: "– no memorized state") {
            var m = TracingModel(); m.prior = .init(new: 0.75, memorized: 0, understood: 0.25); m.surfaceShare = 0
            return Aegis(model: m)
        },
        Arm(name: "– fixed seven-day half-life") {
            var m = TracingModel()
            m.halfLifeRange = m.initialHalfLife...m.initialHalfLife
            return Aegis(model: m)
        },
        Arm(name: "– no hysteresis or back-off") {
            var s = ScaffoldingPolicy.Settings()
            s.restoreFrom = s.fadeTo; s.backoff = 0; s.minimumDwell = 0
            return Aegis(settings: s)
        },
        Arm(name: "– wait never stretches") { var a = Aegis(); a.stretchesWait = false; return a },
        Arm(name: "– help does not wait") { var a = Aegis(); a.waitsForPerson = false; return a },
    ]
}
