import AEGISCore
import Foundation

// Usage: aegis-bench <output.json> [path to UCI SMSSpamCollection]
// Everything here is simulation or software measurement. No human data.

let start = Date(timeIntervalSince1970: 1_800_000_000)
let learnersPerFamily = 1_000
let stepsPerTask = 5
let highStakes: Set<Int> = [2, 4]
/// Twelve task runs over three days. Every policy sees the same layouts.
let schedule: [(layout: Int, day: Double)] = [(0, 0), (0, 0), (0, 0), (0, 0), (0, 2), (0, 2), (1, 2), (1, 2), (1, 5), (2, 5), (2, 5), (2, 5)]
let newLayout = 9

func pad(_ s: String, _ n: Int) -> String { s.padding(toLength: n, withPad: " ", startingAt: 0) }
func f(_ x: Double) -> String { String(format: "%.3f", x) }

struct Stat: Codable { var mean: Double; var ci: Double }
func stat(_ v: [Double]) -> Stat {
    let n = Double(v.count), m = v.reduce(0, +) / n
    let variance = v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / max(1, n - 1)
    return Stat(mean: m, ci: 1.96 * (variance / n).squareRoot())
}

struct Outcome {
    var practicedNow = 0.0, newNow = 0.0, newWeek = 0.0, newMonth = 0.0
    var wholeTaskWeek = 1.0
    var helpPerStep = 0.0, errorsPerStep = 0.0, aloneAtEnd = 0.0
    /// Direction changes per 100 attempts, counted separately for practiced and
    /// unfamiliar layouts: more help on a new layout is intended, not instability.
    var reversals = 0.0
    var able = 0.0, ableHelped = 0.0, stuck = 0.0, stuckAlone = 0.0
    var estimates: [(engine: Double?, bkt: Double, average: Double, truth: Double, alone: Bool?)] = []
}

func simulate(_ arm: Arm, _ family: Family, world: World, seed: UInt64, captureEstimates: Bool = false) -> Outcome {
    var out = Outcome()
    for skill in 0..<stepsPerTask {
        var r = SeededGenerator(seed: seed &* 1_000_003 &+ UInt64(skill))
        var person = family.make(&r)
        let medianTime = exp(r.normal(mean: log(8), sd: 0.6))
        let lift = [0, 0.25 + 0.4 * r.unit(), 0.7 + 0.25 * r.unit(), 0.97]
        // Separate stream, so all policies face the same person and the same luck.
        var luck = SeededGenerator(seed: r.next())
        var policy = arm.make(), classic = OriginalReport(), average = RunningAverage()
        let stakes: Stakes = highStakes.contains(skill) ? .high : .ordinary
        var day = 0.0, seen: Set<Int> = [], lastLevel: [Bool: Int] = [:], lastMove: [Bool: Int] = [:]

        for (run, s) in schedule.enumerated() {
            if s.day > day { person.pass(days: s.day - day); day = s.day }
            person.nextAttempt(&luck)
            let unfamiliar = !seen.isEmpty && !seen.contains(s.layout)
            let now = start + day * 86_400 + Double(run) * 60
            let (level, wait) = policy.plan(run: run, unfamiliar: unfamiliar, stakes: stakes, at: now)
            let seconds = exp(luck.normal(mean: log(medianTime), sd: 0.45))
            let delivered: AssistanceLevel = wait.map { seconds >= $0 } == true ? level : .independent

            let alone = person.ability(layout: s.layout)
            let p = alone + (max(0.98, alone) - alone) * lift[delivered.rawValue]
            let roll = luck.unit(), place = luck.unit()
            let right = roll < p
            if captureEstimates {
                out.estimates.append((policy.prediction(unfamiliar: unfamiliar, at: now),
                                      classic.prediction(unfamiliar: unfamiliar, at: now)!, average.value,
                                      alone, delivered == .independent ? right : nil))
            }
            let knewOld = person.ability(layout: 0) - person.ability(layout: newLayout) > 0.2
            let e: Evidence = right ? .success(delivered) : .error(delivered, atRememberedPlace: unfamiliar && place < (knewOld ? 0.7 : 0.33))
            policy.learn(e, unfamiliar: unfamiliar, seconds: seconds, at: now)
            if captureEstimates {
                classic.learn(e, unfamiliar: unfamiliar, seconds: seconds, at: now)
                average.learn(e)
            }
            person.practice(layout: s.layout, gain: world.gain(help: delivered, correct: right))
            seen.insert(s.layout)

            out.helpPerStep += Double(delivered.rawValue)
            out.errorsPerStep += right ? 0 : 1
            if run >= 9 { out.aloneAtEnd += right && delivered == .independent ? 1 : 0 }
            if alone >= 0.85 { out.able += 1; if delivered > .independent { out.ableHelped += 1 } }
            if alone < 0.5 { out.stuck += 1; if delivered == .independent { out.stuckAlone += 1 } }
            if let l = lastLevel[unfamiliar], l != level.rawValue {
                let move = (level.rawValue - l).signum()
                if let m = lastMove[unfamiliar], move != m { out.reversals += 1 }
                lastMove[unfamiliar] = move
            }
            lastLevel[unfamiliar] = level.rawValue
        }
        out.practicedNow += person.ability(layout: 2)
        out.newNow += person.ability(layout: newLayout)
        person.pass(days: 7)
        let week = person.ability(layout: newLayout)
        out.newWeek += week
        out.wholeTaskWeek *= week
        person.pass(days: 21)
        out.newMonth += person.ability(layout: newLayout)
    }
    let k = Double(stepsPerTask), trials = k * Double(schedule.count)
    out.practicedNow /= k; out.newNow /= k; out.newWeek /= k; out.newMonth /= k
    out.helpPerStep /= trials; out.errorsPerStep /= trials; out.aloneAtEnd /= 3 * k
    out.reversals *= 100 / trials
    return out
}

struct ArmResult: Codable {
    var family: String, arm: String
    var practicedNow, newNow, newWeek, newMonth, wholeTaskWeek, helpPerStep, errorsPerStep, aloneAtEnd, reversals: Stat
    /// Share of attempts by someone already able (true ability ≥ 0.85) that were helped anyway.
    var helpedWhenAble: Double
    /// Share of attempts by someone stuck (true ability < 0.5) that got no help.
    var aloneWhenStuck: Double
    /// Empirical 90th percentile of errors per step across simulated learners.
    var errorsWorstTenth: Double
    /// Paired difference in new-layout success after a week: AEGIS minus this arm.
    var aegisAdvantageWeek: Stat
}

func ratio(_ o: [Outcome], _ a: KeyPath<Outcome, Double>, _ b: KeyPath<Outcome, Double>) -> Double {
    let d = o.reduce(0) { $0 + $1[keyPath: b] }
    return d > 0 ? o.reduce(0) { $0 + $1[keyPath: a] } / d : 0
}

/// Seeds below this were used to calibrate the policy. Reported results use later ones.
let reportingSeed: UInt64 = 1_000_000

func evaluate(_ arms: [Arm], families: [Family], world: World = World(), n: Int = learnersPerFamily,
              from first: UInt64 = reportingSeed, reference: Int = 0) -> [ArmResult] {
    families.flatMap { family -> [ArmResult] in
        let all = arms.map { arm in (0..<n).map { simulate(arm, family, world: world, seed: first + UInt64($0)) } }
        return zip(arms, all).map { arm, o in
            ArmResult(family: family.rawValue, arm: arm.name, practicedNow: stat(o.map(\.practicedNow)), newNow: stat(o.map(\.newNow)),
                      newWeek: stat(o.map(\.newWeek)), newMonth: stat(o.map(\.newMonth)), wholeTaskWeek: stat(o.map(\.wholeTaskWeek)),
                      helpPerStep: stat(o.map(\.helpPerStep)), errorsPerStep: stat(o.map(\.errorsPerStep)), aloneAtEnd: stat(o.map(\.aloneAtEnd)),
                      reversals: stat(o.map(\.reversals)),
                      helpedWhenAble: ratio(o, \.ableHelped, \.able), aloneWhenStuck: ratio(o, \.stuckAlone, \.stuck),
                      errorsWorstTenth: o.map(\.errorsPerStep).sorted()[o.count * 9 / 10], aegisAdvantageWeek: stat(zip(all[reference], o).map { $0.newWeek - $1.newWeek }))
        }
    }
}

// MARK: Mastery estimation

struct EstimatorResult: Codable { var family: String, estimator: String; var rmse, bias, brier, auc: Double }

func auc(_ scored: [(Double, Bool)]) -> Double {
    let s = scored.sorted { $0.0 < $1.0 }
    var rankSum = 0.0, i = 0
    while i < s.count {
        var j = i
        while j < s.count, s[j].0 == s[i].0 { j += 1 }
        let rank = Double(i + j + 1) / 2
        for k in i..<j where s[k].1 { rankSum += rank }
        i = j
    }
    let pos = Double(s.count { $0.1 }), neg = Double(s.count) - pos
    return pos > 0 && neg > 0 ? (rankSum - pos * (pos + 1) / 2) / (pos * neg) : 0.5
}

func estimation() -> [EstimatorResult] {
    Family.allCases.flatMap { family -> [EstimatorResult] in
        let e = (0..<learnersPerFamily).flatMap {
            simulate(Arm.main[0], family, world: World(), seed: reportingSeed + UInt64($0), captureEstimates: true).estimates
        }
        func score(_ name: String, _ f: (Int) -> Double) -> EstimatorResult {
            let rmse = (e.indices.reduce(0) { $0 + pow(f($1) - e[$1].truth, 2) } / Double(e.count)).squareRoot()
            let bias = e.indices.reduce(0) { $0 + f($1) - e[$1].truth } / Double(e.count)
            let tested = e.indices.filter { e[$0].alone != nil }
            let brier = tested.reduce(0) { $0 + pow(f($1) - (e[$1].alone! ? 1 : 0), 2) } / Double(tested.count)
            return .init(family: family.rawValue, estimator: name, rmse: rmse, bias: bias, brier: brier, auc: auc(tested.map { (f($0), e[$0].alone!) }))
        }
        let base = e.reduce(0) { $0 + $1.truth } / Double(e.count)
        return [score("AEGIS three-state mixture") { e[$0].engine! }, score("Classic BKT, help = failure") { e[$0].bkt },
                score("Running average") { e[$0].average }, score("Constant (best possible)") { _ in base }]
    }
}

// MARK: Touch

struct TouchResult: Codable { var sd, bias: Double; var heavyTails: Bool; var miss44, missSpreadOnly, missAegis, meanSize: Double }

func touch() -> [TouchResult] {
    var out: [TouchResult] = []
    for sd in [5.0, 9, 13, 17] { for bias in [0.0, 8] { for heavy in [false, true] {
        var r = SeededGenerator(seed: 77)
        var miss = [0.0, 0, 0], size = 0.0, n = 0.0
        func tap() -> TouchOffset {
            let scale = heavy && r.unit() < 0.1 ? 2.5 : 1
            return .init(dx: r.normal(sd: sd * scale), dy: r.normal(mean: bias, sd: sd * scale))
        }
        for _ in 0..<400 {
            var m = MotorModel()
            for _ in 0..<30 { m.record(tap()) }
            let spread = max(44, 1.1 * max(m.axis(\.dx).effectiveWidth, m.axis(\.dy).effectiveWidth))
            let chosen = (TargetSize.suggestion(from: m, current: .standard, declined: []) ?? .standard).rawValue
            size += chosen
            for _ in 0..<50 {
                let t = tap(), reach = max(abs(t.dx), abs(t.dy)) * 2
                miss[0] += reach > 44 ? 1 : 0; miss[1] += reach > spread ? 1 : 0; miss[2] += reach > chosen ? 1 : 0
                n += 1
            }
        }
        out.append(.init(sd: sd, bias: bias, heavyTails: heavy, miss44: miss[0] / n, missSpreadOnly: miss[1] / n, missAegis: miss[2] / n, meanSize: size / 400))
    }}}
    return out
}

// MARK: Signal detection measurement

struct DetectionResult: Codable { var items: Int; var trueSensitivity, meanEstimate, sdEstimate: Double }

func detection() -> [DetectionResult] {
    [0.0, 1.0, 2.0].flatMap { d in [8, 16, 32, 96].map { items in
        var r = SeededGenerator(seed: 5)
        let est = (0..<4_000).map { _ -> Double in
            var s = DetectionScore()
            for i in 0..<items { s.record(deservedCheck: i % 2 == 0, choseToCheck: r.normal(mean: i % 2 == 0 ? d : 0) > d / 2) }
            return s.sensitivity!
        }
        let m = est.reduce(0, +) / 4_000
        return .init(items: items, trueSensitivity: d, meanEstimate: m, sdEstimate: (est.reduce(0) { $0 + pow($1 - m, 2) } / 3_999).squareRoot())
    }}
}

// MARK: Cue detector on external messages

struct CueResult: Codable { var source: String; var spam, spamWithCue, ham, hamWithCue: Int; var hamByKind: [String: Int]; var spamByKind: [String: Int]; var spamWithTwoCues, hamWithTwoCues: Int }

func cues(_ path: String) -> CueResult? {
    guard let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? (try? String(contentsOfFile: path, encoding: .isoLatin1)) else { return nil }
    let d = CueDetector()
    var out = CueResult(source: "UCI SMS Spam Collection", spam: 0, spamWithCue: 0, ham: 0, hamWithCue: 0, hamByKind: [:], spamByKind: [:], spamWithTwoCues: 0, hamWithTwoCues: 0)
    for line in text.split(whereSeparator: \.isNewline) {
        let parts = line.split(separator: "\t", maxSplits: 1)
        guard parts.count == 2 else { continue }
        let found = d.cues(in: String(parts[1]))
        if parts[0] == "spam" {
            out.spam += 1; if !found.isEmpty { out.spamWithCue += 1 }; if found.count > 1 { out.spamWithTwoCues += 1 }
            for c in found { out.spamByKind[c.kind.rawValue, default: 0] += 1 }
        } else {
            out.ham += 1; if !found.isEmpty { out.hamWithCue += 1 }; if found.count > 1 { out.hamWithTwoCues += 1 }
            for c in found { out.hamByKind[c.kind.rawValue, default: 0] += 1 }
        }
    }
    return out
}

// MARK: Speed and memory

struct Performance: Codable { var platform: String; var observeMicroseconds, fullTaskMicroseconds, cueMicroseconds: Double; var learnerBytes: Int; var residentMegabytes: Double? }

func performance() -> Performance {
    func time(_ n: Int, _ f: () -> Void) -> Double {
        let t = ContinuousClock.now
        for _ in 0..<n { f() }
        let c = (ContinuousClock.now - t).components
        return (Double(c.seconds) * 1e6 + Double(c.attoseconds) * 1e-12) / Double(n)
    }
    var b = SkillBelief(), p = ScaffoldingPolicy(), i = 0
    let observe = time(20_000) {
        i += 1
        _ = p.nextLevel(for: b, on: .practiced, stakes: .high)
        b.observe(i % 5 == 0 ? .error(.spoken, atRememberedPlace: false) : .success(.independent), on: .practiced)
    }
    var l = Learner()
    for k in 0..<200 {
        let id = ScenarioID.allCases[k % 5]
        var s = RehearsalSession(id, variation: Variation.all[k % 81], learner: l, now: 0, date: start + Double(k) * 3_600), t = 0.0
        while !s.isFinished { t += 1; while let d = s.nextDigit { s.type(d, t) }; _ = s.choose(s.step.goalControl!.id, t) }
        l = s.learner
    }
    let task = time(300) {
        var s = RehearsalSession(.sendMoney, variation: .first, learner: l, now: 0, date: start), t = 0.0
        while !s.isFinished { t += 1; while let d = s.nextDigit { s.type(d, t) }; _ = s.choose(s.step.goalControl!.id, t) }
    }
    let d = CueDetector(), m = ScenarioLibrary.messages
    var j = 0
    let cue = time(4_000) { j += 1; _ = d.cues(in: m[j % m.count].text) }
    var resident: Double?
    if let s = try? String(contentsOfFile: "/proc/self/status", encoding: .utf8), let line = s.split(separator: "\n").first(where: { $0.hasPrefix("VmHWM") }),
       let kb = Double(line.split(whereSeparator: { !$0.isNumber }).first ?? "") { resident = kb / 1024 }
    #if arch(x86_64)
    let architecture = "x86_64"
    #elseif arch(arm64)
    let architecture = "arm64"
    #else
    let architecture = "other architecture"
    #endif
    #if DEBUG
    let configuration = "debug"
    #else
    let configuration = "release"
    #endif
    let platform = "\(ProcessInfo.processInfo.operatingSystemVersionString), \(architecture), \(configuration) build"
    return Performance(platform: platform, observeMicroseconds: observe, fullTaskMicroseconds: task, cueMicroseconds: cue,
                       learnerBytes: (try? JSONEncoder().encode(l).count) ?? 0, residentMegabytes: resident)
}

// MARK: Calibration

if CommandLine.arguments.dropFirst().first == "protection-fixture" {
    guard CommandLine.arguments.count == 2 else { exit(2) }
    exit(protectionFixture())
}

if CommandLine.arguments.dropFirst().first == "protection" {
    exit(protection(Array(CommandLine.arguments.dropFirst(2))))
}

/// `aegis-bench calibrate`: choose fading thresholds on two design families.
/// Criterion fixed beforehand: in each, no more errors than the two-in-a-row
/// staircase, and among those, the best new-layout success after a week.
if CommandLine.arguments.dropFirst().first == "calibrate" {
    let design: [Family] = [.activation, .logistic]
    let limit = evaluate([Arm.main[6]], families: design, n: 400, from: 0)
    var best: (score: Double, line: String)?
    for a in [0.46, 0.54, 0.62, 0.70, 0.78, 0.86] { for b in [0.36, 0.42, 0.48, 0.55, 0.66] where b <= a { for hi in [0.0, 0.06, 0.12] { for gap in [0.10, 0.18] { for limit_ in [0.25, 0.3, 0.4, 0.5] {
        let r = evaluate([Arm(name: "x") {
            var s = ScaffoldingPolicy.Settings()
            s.fadeTo = [a, b, 0.30]; s.restoreFrom = [a - gap, b - gap, 0.16]; s.fadeToIndependentWithCare = a + hi
            var x = Aegis(settings: s); x.stretchLimit = limit_
            return x
        }], families: design, n: 400, from: 0)
        let ok = zip(r, limit).allSatisfy { $0.errorsPerStep.mean <= $1.errorsPerStep.mean }
        let score = r.reduce(0) { $0 + $1.newWeek.mean } / 2
        let line = "\(a) \(b) care+\(hi) gap \(gap) stretch \(limit_): week \(f(score)) errors \(r.map { f($0.errorsPerStep.mean) }) help \(r.map { f($0.helpPerStep.mean) }) flips \(r.map { f($0.reversals.mean) })"
        if ok, score > best?.score ?? 0 { best = (score, line); print("best so far:", line) }
        if CommandLine.arguments.contains("--all") { print(ok ? "ok  " : "over", line) }
    }}}}}
    print("staircase week", f(limit.reduce(0) { $0 + $1.newWeek.mean } / 2), "errors", limit.map { f($0.errorsPerStep.mean) }, "flips", limit.map { f($0.reversals.mean) })
    exit(0)
}

/// Design check for the practice planner, on the two design families and seeds
/// from 0. Rule fixed beforehand: it ships only if it beats rotation after a
/// month, beyond the 95% interval, in both families and both schedules.
if CommandLine.arguments.dropFirst().first == "planner" {
    printPlanning(planning(families: [.activation, .logistic], n: 400, from: 0))
    exit(0)
}

// MARK: Run

struct SensitivityRow: Codable { var watching, errorLearning: Double; var family, arm: String; var newWeek, aegisAdvantageWeek, helpPerStep, errorsPerStep: Stat }
struct Report: Codable {
    var learnersPerFamily: Int
    var main, ablations: [ArmResult]
    var sensitivity: [SensitivityRow]
    var thresholds: [ArmResult]
    var estimation: [EstimatorResult]
    var touch: [TouchResult]
    var detection: [DetectionResult]
    var cues: CueResult?
    var performance: Performance
    var planning: [PlanningResult]
}

var sensitivity: [SensitivityRow] = []
for w in [0.3, 0.6, 1.0, 1.4] { for e in [0.3, 0.6, 1.0] {
    for x in evaluate(Arm.main, families: [.activation, .logistic], world: World(watching: w, errorLearning: e), n: 300) {
        sensitivity.append(.init(watching: w, errorLearning: e, family: x.family, arm: x.arm, newWeek: x.newWeek,
                                 aegisAdvantageWeek: x.aegisAdvantageWeek, helpPerStep: x.helpPerStep, errorsPerStep: x.errorsPerStep))
    }
}}
let shifted: [Arm] = [-0.15, -0.08, 0, 0.08, 0.15].map { delta in
    Arm(name: "fade thresholds \(delta > 0 ? "+" : "")\(delta)") {
        var s = ScaffoldingPolicy.Settings()
        s.fadeTo = s.fadeTo.map { min(0.95, $0 + delta) }
        s.restoreFrom = s.restoreFrom.map { max(0.02, $0 + delta) }
        s.fadeToIndependentWithCare = min(0.95, s.fadeToIndependentWithCare + delta)
        return Aegis(settings: s)
    }
}

let report = Report(
    learnersPerFamily: learnersPerFamily,
    main: evaluate(Arm.main, families: Family.allCases),
    ablations: evaluate(Arm.ablations, families: Family.allCases),
    sensitivity: sensitivity,
    thresholds: evaluate(shifted, families: [.activation, .logistic], n: 500, reference: 2),
    estimation: estimation(), touch: touch(), detection: detection(),
    cues: CommandLine.arguments.count > 2 ? cues(CommandLine.arguments[2]) : nil,
    performance: performance(),
    planning: planning(families: Family.allCases, n: learnersPerFamily, from: reportingSeed))

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "results.json"
try encoder.encode(report).write(to: URL(fileURLWithPath: output))

for (title, rows) in [("MAIN", report.main), ("ABLATIONS", report.ablations), ("THRESHOLDS", report.thresholds)] {
    print("\n\(title)\n" + pad("family", 12) + pad("arm", 30) + "pract  new    week   month  help   errors alone  flips  wasted stuck  worst10 AEGIS-arm(week)")
    for x in rows {
        print(pad(x.family, 12) + pad(x.arm, 30) + [x.practicedNow, x.newNow, x.newWeek, x.newMonth, x.helpPerStep, x.errorsPerStep, x.aloneAtEnd, x.reversals].map { f($0.mean) }.joined(separator: "  ")
            + "  " + [x.helpedWhenAble, x.aloneWhenStuck, x.errorsWorstTenth].map(f).joined(separator: "  ") + "  " + f(x.aegisAdvantageWeek.mean) + "±" + f(x.aegisAdvantageWeek.ci))
    }
}
print("\nESTIMATION"); for x in report.estimation { print(pad(x.family, 12), pad(x.estimator, 30), f(x.rmse), f(x.bias), f(x.brier), f(x.auc)) }
print("\nTOUCH"); for x in report.touch { print(x.sd, x.bias, x.heavyTails, f(x.miss44), f(x.missSpreadOnly), f(x.missAegis), f(x.meanSize)) }
print("\nDETECTION"); for x in report.detection { print(x.items, x.trueSensitivity, f(x.meanEstimate), f(x.sdEstimate)) }
if let c = report.cues { print("\nCUES", c) }
print("\nPERFORMANCE", report.performance)
printPlanning(report.planning)
