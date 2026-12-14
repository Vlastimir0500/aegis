import Foundation
import Testing
@testable import AEGISCore

private let origin = Date(timeIntervalSince1970: 1_800_000_000)
private let day = 86_400.0

/// Exercise belief updates through the same session and persistence boundary
/// that the app uses, including opening a rehearsal and leaving it unfinished.
@Suite struct ContinuityTests {
    private func start(_ id: ScenarioID, _ learner: Learner, days: Double) -> RehearsalSession {
        let step = ScenarioLibrary.make(id).steps[0]
        return RehearsalSession(id, variation: .first, learner: learner, now: 0,
                                date: origin + day * days, only: [step.id])
    }

    private func finish(_ session: inout RehearsalSession) {
        let goal = session.step.goalControl!.id
        #expect(session.choose(goal, 1) == .finished)
    }

    @Test(arguments: ScenarioID.allCases) func firstActionUsesFullGapAfterRelaunch(_ id: ScenarioID) throws {
        var initial = start(id, Learner(), days: 0)
        let skill = initial.step.skill
        finish(&initial)
        let saved = try JSONEncoder().encode(initial.learner)
        let loaded = try JSONDecoder().decode(Learner.self, from: saved)
        var success = start(id, loaded, days: 7)
        var corrected = success, helped = success
        finish(&success)
        #expect(success.learner.belief(skill).halfLife == 14)

        let other = try #require(corrected.step.controls.first { !$0.isGoal })
        guard case .tryAgain = corrected.choose(other.id, 0.5) else {
            Issue.record("An incorrect selection must stay on the same step")
            return
        }
        finish(&corrected)
        let result = corrected.learner.belief(skill)
        #expect(abs(result.halfLife - 4.9) < 1e-12)
        #expect(result.observations == 2)

        helped.requestHelp(0.5)
        finish(&helped)
        #expect(helped.learner.belief(skill).halfLife == 7)
    }

    @Test func stoppingBeforeAChoicePreservesTheLastPracticeDateAndPolicy() {
        var first = start(.sendMoney, Learner(), days: 0)
        finish(&first)
        let saved = first.learner
        var paused = start(.sendMoney, saved, days: 6)
        paused.requestHelp(1)
        paused.stop()
        #expect(paused.learner.beliefs == saved.beliefs)
        #expect(paused.learner.policies == saved.policies)
        #expect(paused.learner.records.last?.outcome == .stopped)
        var next = start(.sendMoney, paused.learner, days: 7)
        finish(&next)
        #expect(next.learner.belief(next.step.skill).halfLife == 14)
    }

    @Test func plansFromTodaysEstimateWithoutConsumingTheGap() {
        var learner = Learner()
        for _ in 0..<12 {
            var s = start(.payBill, learner, days: 0)
            finish(&s)
            learner = s.learner
        }
        #expect(start(.payBill, learner, days: 0).plan.level == .independent)
        var after = start(.payBill, learner, days: 180)
        #expect(after.plan.level == .spoken)
        #expect(after.learner == learner)
        finish(&after)
        #expect(after.learner.belief(after.step.skill).halfLife == 14)
    }

    @Test(arguments: 0..<30) func sessionAgreesWithDirectBayesianUpdate(seed: Int) throws {
        var rng = SeededGenerator(seed: UInt64(seed))
        var learner = Learner(), belief = SkillBelief()
        var days = 0.0
        for _ in 0..<30 {
            days += Double(rng.next() % 22)
            var s = start(.sendMoney, learner, days: days)
            let help = AssistanceLevel.allCases.randomElement(using: &rng)!
            for _ in 0..<help.rawValue { s.requestHelp(0) }
            let evidence: Evidence
            switch rng.next() % 5 {
            case 0:
                evidence = .abandoned
                s.stop()
            case 1:
                evidence = .error(help, atRememberedPlace: false)
                let other = try #require(s.step.controls.first { !$0.isGoal })
                _ = s.choose(other.id, 0.5)
                finish(&s)
            default:
                evidence = .success(help)
                finish(&s)
            }
            belief.observe(evidence, on: .practiced, at: origin + days * day)
            learner = s.learner
            #expect(learner.belief(s.step.skill) == belief)
        }
    }

    /// Fork at each reachable step, try each control, then follow the correct
    /// path. Every wrong choice must be recoverable and counted exactly once.
    @Test(arguments: ScenarioID.allCases) func allControlTransitions(_ id: ScenarioID) {
        for v in Variation.all {
            var s = RehearsalSession(id, variation: v, learner: Learner(), now: 0, date: origin)
            for (index, step) in s.rehearsal.steps.enumerated() {
                let now = Double(index + 1)
                let goal = step.goalControl!.id
                let expected: RehearsalSession.Response = index + 1 == s.rehearsal.steps.count ? .finished : .advanced
                for control in step.controls where !control.isGoal || step.kind == .keypad {
                    var branch = s
                    guard case .tryAgain(let reason) = branch.choose(control.id, now) else {
                        Issue.record("Expected correction for \(id) \(v.key) \(step.id) \(control.id)")
                        return
                    }
                    #expect(!reason.isEmpty && branch.stepIndex == index)
                    let afterError = branch.learner.beliefs
                    while let digit = branch.nextDigit { branch.type(digit, now) }
                    #expect(branch.choose(goal, now) == expected)
                    #expect(branch.learner.beliefs == afterError)
                    #expect(branch.records.last?.errors == 1)
                }
                while let digit = s.nextDigit { s.type(digit, now) }
                #expect(s.choose(goal, now) == expected)
            }
            #expect(s.isFinished && s.learner.records.count == 1)
        }
    }

    @Test func lateCallbacksCannotChangeFinishedPractice() {
        var s = RehearsalSession(.sendMoney, variation: .first, learner: Learner(), now: 0,
                                 date: origin, only: ["amount"])
        while let digit = s.nextDigit { s.type(digit, 0) }
        finish(&s)
        let saved = s.learner, entry = s.entry
        s.erase(2)
        s.recordTouch(.init(dx: 2, dy: 3))
        s.requestHelp(3)
        s.stop()
        #expect(s.tick(120) == nil)
        #expect(s.learner == saved && s.entry == entry)
    }
}

@Suite struct NumericalBoundaryTests {
    @Test func datedAbandonmentIsNeutral() {
        var b = SkillBelief()
        b.observe(.success(.independent), on: .practiced, at: origin)
        let before = b
        b.observe(.abandoned, on: .practiced, at: origin + 5 * day)
        #expect(b == before)
    }

    @Test func impossibleObservationCannotEraseAllPosteriorMass() {
        var model = TracingModel()
        model.prior = .init(new: 1, memorized: 0, understood: 0)
        model.guessGrid = [0]
        var b = SkillBelief(model: model)
        let before = b
        b.observe(.success(.independent), on: .practiced)
        #expect(b == before)
        b.observe(.error(.independent, atRememberedPlace: false), on: .practiced)
        #expect(abs(b.state.sum - 1) < 1e-12 && b.observations == 1)
    }

    @Test func inverseNormalStaysFiniteAtRepresentableTails() {
        let probabilities = [Double.leastNonzeroMagnitude, Double.leastNonzeroMagnitude * 1024, Double.leastNormalMagnitude / 8,
                             Double.leastNormalMagnitude, 1e-100, 0.5, 1.0.nextDown]
        let values = probabilities.map(Normal.quantile)
        let allFinite = values.allSatisfy(\.isFinite)
        #expect(allFinite)
        #expect(values == values.sorted())
        #expect(abs(values[0] + 38.467405617144344) < 1e-6)
        #expect(Normal.quantile(.nan).isNaN)
    }

    @Test func regressionRejectsInvalidSamplesAndAvoidsIntermediateOverflow() throws {
        #expect(FittsModel(difficulty: [1, 2, 3], time: [1, .nan, 3]) == nil)
        #expect(FittsModel(difficulty: [1, 2, 3], time: [1, .infinity, 3]) == nil)
        let x = [1e100, 2e100, 3e100]
        let fit = try #require(FittsModel(difficulty: x, time: x.map { 2 * $0 }))
        #expect(abs(fit.r2 - 1) < 1e-12)
        #expect(abs(fit.slope - 2) < 1e-12)
    }

    @Test(arguments: 0..<40) func motorAdviceIsSymmetricAndNeverShrinks(seed: Int) {
        var rng = SeededGenerator(seed: UInt64(seed))
        var original = MotorModel(), mirrored = MotorModel()
        for _ in 0..<72 {
            let x = rng.normal(mean: 8, sd: 14), y = rng.normal(sd: 9)
            original.record(.init(dx: x, dy: y))
            mirrored.record(.init(dx: -y, dy: -x))
        }
        #expect(original.recommendedTarget == mirrored.recommendedTarget)
        for size in TargetSize.allCases {
            if let larger = TargetSize.suggestion(from: original, current: size, declined: []) {
                #expect(larger > size)
                #expect(TargetSize.suggestion(from: original, current: size, declined: [larger]) == nil)
            }
        }
    }
}
