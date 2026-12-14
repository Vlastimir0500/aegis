import AEGISCore
import Foundation

/// Which rehearsal comes next? Every arm gets the same number of sessions, the
/// same people, and the same adaptive help. Only the choice of rehearsal differs.
enum Chooser: String, CaseIterable, Codable, Sendable {
    case planner = "Model-based planner"
    case rotation = "Rotation"
    case random = "Random"
    case weakest = "Weakest first"
    case blocked = "One at a time"
}

struct PlanningResult: Codable {
    var family, schedule, arm: String
    /// Chance of unaided success on a never-seen layout, averaged over all skills.
    var week, month, errorsPerStep: Stat
    /// Paired difference after a month: planner minus this arm.
    var plannerAdvantageMonth: Stat
}

let planningSchedules: [(name: String, days: [Double])] = [
    ("15 sessions in 3 weeks", [0, 1, 2, 4, 5, 7, 8, 10, 12, 14, 15, 17, 19, 20, 21]),
    ("6 sessions in 2 weeks", [0, 2, 5, 8, 11, 14]),
]

private let scenarioSteps: [ScenarioID: [(skill: SkillID, stakes: Stakes)]] = Dictionary(uniqueKeysWithValues: ScenarioID.allCases.map { s in
    (s, ScenarioLibrary.make(s).steps.map { ($0.skill, $0.stakes) })
})
private let usedSkills = SkillID.allCases.filter { k in scenarioSteps.values.contains { $0.contains { $0.skill == k } } }

private func simulatePlanning(_ arm: Chooser, _ family: Family, days: [Double], seed: UInt64) -> (week: Double, month: Double, errors: Double) {
    let scenarios = ScenarioID.allCases
    var people: [SkillID: any SimulatedLearner] = [:], times: [SkillID: Double] = [:], lifts: [SkillID: [Double]] = [:], luck: [SkillID: SeededGenerator] = [:]
    var engines: [SkillID: Aegis] = [:], seen: [SkillID: Set<Int>] = [:]
    for (i, k) in usedSkills.enumerated() {
        var r = SeededGenerator(seed: seed &* 1_000_003 &+ UInt64(i))
        people[k] = family.make(&r)
        times[k] = exp(r.normal(mean: log(8), sd: 0.6))
        lifts[k] = [0, 0.25 + 0.4 * r.unit(), 0.7 + 0.25 * r.unit(), 0.97]
        luck[k] = SeededGenerator(seed: r.next())
        engines[k] = Aegis()
    }
    var dice = SeededGenerator(seed: seed &+ 77), learner = Learner()
    var visits: [ScenarioID: Int] = [:], day = 0.0, errors = 0.0, steps = 0.0
    var lastVisits: [ScenarioID: Date] = [:]
    for (session, today) in days.enumerated() {
        if today > day { for k in usedSkills { people[k]!.pass(days: today - day) }; day = today }
        let now = start + day * 86_400
        for k in usedSkills where engines[k]!.belief.lastPracticed != nil {
            learner.beliefs[k] = engines[k]!.belief
            learner.policies[k] = engines[k]!.policy
        }
        let choice: ScenarioID
        switch arm {
        case .planner: choice = ValuePlanner.next(for: learner, at: now, lastVisits: lastVisits)
        case .rotation: choice = scenarios[session % scenarios.count]
        case .random: choice = scenarios[min(Int(dice.unit() * Double(scenarios.count)), scenarios.count - 1)]
        case .blocked: choice = scenarios[session * scenarios.count / days.count]
        case .weakest:
            func level(_ s: ScenarioID) -> Double {
                let m = Set(scenarioSteps[s]!.map(\.skill)).sorted { $0.rawValue < $1.rawValue }.map { k -> Double in
                    learner.belief(k).projected(to: now).mastery(.unfamiliar)
                }
                return m.reduce(0, +) / Double(m.count)
            }
            choice = scenarios.min { level($0) < level($1) }!
        }
        // The layout changes on every second visit, as it does for someone learning well.
        let layout = scenarios.firstIndex(of: choice)! * 100 + visits[choice, default: 0] / 2
        visits[choice, default: 0] += 1
        for step in scenarioSteps[choice]! {
            let k = step.skill
            people[k]!.nextAttempt(&luck[k]!)
            let unfamiliar = !(seen[k] ?? []).isEmpty && !(seen[k]!.contains(layout))
            let (level, wait) = engines[k]!.plan(run: session, unfamiliar: unfamiliar, stakes: step.stakes, at: now)
            let seconds = exp(luck[k]!.normal(mean: log(times[k]!), sd: 0.45))
            let help: AssistanceLevel = wait.map { seconds >= $0 } == true ? level : .independent
            let alone = people[k]!.ability(layout: layout)
            let right = luck[k]!.unit() < alone + (max(0.98, alone) - alone) * lifts[k]![help.rawValue]
            engines[k]!.learn(right ? .success(help) : .error(help, atRememberedPlace: false), unfamiliar: unfamiliar, seconds: seconds,
                              at: now)
            people[k]!.practice(layout: layout, gain: World().gain(help: help, correct: right))
            errors += right ? 0 : 1
            steps += 1
        }
        // Contexts become familiar at completion, just as in a full rehearsal.
        for step in scenarioSteps[choice]! { seen[step.skill, default: []].insert(layout) }
        lastVisits[choice] = now
    }
    func outcome() -> Double { usedSkills.reduce(0) { $0 + people[$1]!.ability(layout: 9_999) } / Double(usedSkills.count) }
    for k in usedSkills { people[k]!.pass(days: 7) }
    let week = outcome()
    for k in usedSkills { people[k]!.pass(days: 23) }
    return (week, outcome(), errors / steps)
}

func planning(families: [Family], n: Int, from first: UInt64) -> [PlanningResult] {
    planningSchedules.flatMap { schedule in families.flatMap { family -> [PlanningResult] in
        let all = Chooser.allCases.map { arm in (arm, (0..<n).map { simulatePlanning(arm, family, days: schedule.days, seed: first + UInt64($0)) }) }
        let reference = all[0].1
        return all.map { arm, o in
            PlanningResult(family: family.rawValue, schedule: schedule.name, arm: arm.rawValue, week: stat(o.map(\.week)), month: stat(o.map(\.month)),
                           errorsPerStep: stat(o.map(\.errors)), plannerAdvantageMonth: stat(zip(reference, o).map { $0.month - $1.month }))
        }
    }}
}

func printPlanning(_ rows: [PlanningResult]) {
    print("\nPLANNING")
    for x in rows {
        print(pad(x.schedule, 24), pad(x.family, 11), pad(x.arm, 18), "week", f(x.week.mean), "month", f(x.month.mean), "errors", f(x.errorsPerStep.mean),
              "planner-arm", f(x.plannerAdvantageMonth.mean), "±", f(x.plannerAdvantageMonth.ci))
    }
}
