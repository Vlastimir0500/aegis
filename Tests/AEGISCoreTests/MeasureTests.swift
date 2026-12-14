import Foundation
import Testing
@testable import AEGISCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func task(_ helps: [Int], errors: Int = 0, finished: Int? = nil, _ o: TaskOutcome = .completed,
                  _ f: Familiarity = .practiced, gap: Double? = nil, at d: Double = 0) -> TaskRecord {
    let done = finished ?? helps.count
    return TaskRecord(scenario: .sendMoney, variationKey: "x", familiarity: f, outcome: o,
                      steps: helps.enumerated().map {
                          .init(skill: .checkDetails, stakes: $0.offset % 2 == 0 ? .high : .ordinary,
                                help: AssistanceLevel(rawValue: $0.element)!, errors: errors, finished: $0.offset < done)
                      },
                      date: t0 + d, daysSinceLast: gap)
}

@Suite struct IndependenceTests {
    @Test func perfectAttemptScoresOne() { #expect(IndependenceIndex.score(task([0, 0, 0, 0])) == 1) }
    @Test func demonstratedAttemptIsLow() { #expect(abs(IndependenceIndex.score(task([3, 3, 3])) - 0.1) < 1e-12) }
    @Test func incorrectResultScoresZero() { #expect(IndependenceIndex.score(task([0, 0, 0], .wrongResult)) == 0) }
    @Test func emptyTaskScoresZero() { #expect(IndependenceIndex.score(task([])) == 0) }

    @Test func stoppingCannotScoreAboveHalf() {
        for done in 0...6 { #expect(IndependenceIndex.score(task([0, 0, 0, 0, 0, 0], finished: done, .stopped)) <= 0.5) }
        #expect(IndependenceIndex.score(task([0, 0, 0, 0], finished: 0, .stopped)) == 0)
    }

    @Test func claimedCompletionWithMissingStepsIsNotBelieved() {
        #expect(IndependenceIndex.score(task([0, 0, 0, 0], finished: 2, .completed)) <= 0.5)
    }

    @Test(arguments: 0..<200) func boundedAndMonotone(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed))
        let helps = (0..<Int.random(in: 1...8, using: &r)).map { _ in Int.random(in: 0...3, using: &r) }
        let e = Int.random(in: 0...5, using: &r)
        let s = IndependenceIndex.score(task(helps, errors: e))
        #expect((0...1).contains(s))
        #expect(IndependenceIndex.score(task(helps, errors: e + 1)) <= s)
        let i = Int.random(in: 0..<helps.count, using: &r)
        if helps[i] < 3 {
            var more = helps
            more[i] += 1
            #expect(IndependenceIndex.score(task(more, errors: e)) < s)
        }
    }

    @Test func cannotReachOneOnTheFirstDayOrOnOneLayout() {
        let sameLayout = (0..<50).map { task([0, 0, 0], at: Double($0)) }
        #expect(abs(IndependenceIndex.summarize(sameLayout).index - 0.45) < 1e-12)
        let withNew = sameLayout + [task([0, 0, 0], .completed, .unfamiliar, at: 60)]
        #expect(abs(IndependenceIndex.summarize(withNew).index - 0.80) < 1e-12)
        let later = withNew + [task([0, 0, 0], gap: 3, at: 400_000)]
        #expect(abs(IndependenceIndex.summarize(later).index - 1) < 1e-12)
    }

    @Test func unmeasuredIsReportedAsUnmeasured() {
        let s = IndependenceIndex.summarize([task([3, 3])])
        #expect(s.unfamiliar == nil && s.retained == nil && abs(s.measurable - 0.45) < 1e-12)
        #expect(IndependenceIndex.summarize([]).index == 0)
    }

    @Test func recentAttemptsCountMore() {
        let improving = IndependenceIndex.summarize([task([3, 3], at: 0), task([0, 0], at: 1)]).index
        let declining = IndependenceIndex.summarize([task([0, 0], at: 0), task([3, 3], at: 1)]).index
        #expect(improving > declining)
    }
}

@Suite struct MotorTests {
    private func model(sd: Double, bias: Double = 0, n: Int = 60, seed: UInt64 = 1) -> MotorModel {
        var m = MotorModel(), r = SeededGenerator(seed: seed)
        for _ in 0..<n { m.record(.init(dx: r.normal(sd: sd), dy: r.normal(mean: bias, sd: sd))) }
        return m
    }

    @Test func effectiveWidthConstant() { #expect(abs(MotorModel.effectiveWidthFactor - 4.133) < 0.001) }

    @Test func effectiveWidthCoversNinetySixPercent() {
        let half = MotorModel.effectiveWidthFactor / 2
        #expect(abs((Normal.cdf(half) - Normal.cdf(-half)) - 0.961) < 0.001)
    }

    @Test func noAdviceWithoutEvidence() {
        #expect(MotorModel().recommendedTarget == nil)
        #expect(model(sd: 30, n: 11).recommendedTarget == nil)
    }

    @Test func steadierHandsNeedLessRoom() {
        #expect(model(sd: 4).recommendedTarget! < model(sd: 14).recommendedTarget!)
        #expect(TargetSize.suggestion(from: model(sd: 4), current: .standard, declined: []) == nil)
        #expect(TargetSize.suggestion(from: model(sd: 17), current: .standard, declined: [])! > .standard)
    }

    @Test func systematicOffsetNeedsRoomThatSpreadAloneMisses() {
        #expect(model(sd: 8, bias: 14).recommendedTarget! > model(sd: 8).recommendedTarget! + 15)
    }

    @Test func oneStrayTouchDoesNotResizeAnything() {
        var m = model(sd: 5, n: 30)
        let before = m.recommendedTarget!
        m.record(.init(dx: 150, dy: -120))
        #expect(abs(m.recommendedTarget! - before) < 4)
    }

    @Test func declinedSuggestionsStayDeclined() {
        let m = model(sd: 17)
        let s = TargetSize.suggestion(from: m, current: .standard, declined: [])!
        #expect(TargetSize.suggestion(from: m, current: .standard, declined: [s]) == nil)
    }

    @Test func ignoresInvalidTouches() {
        var m = MotorModel()
        m.record(.init(dx: .nan, dy: 0)); m.record(.init(dx: .infinity, dy: 1)); m.record(.init(dx: 900, dy: 0))
        #expect(m.touches.isEmpty)
    }

    @Test func keepsOnlyRecentTouches() { #expect(model(sd: 5, n: 500).touches.count == MotorModel.window) }

    @Test func fittsRecoversKnownLaw() {
        let id = Array(stride(from: 1.0, through: 6, by: 0.5))
        let f = FittsModel(difficulty: id, time: id.map { 0.2 + 0.15 * $0 })!
        #expect(abs(f.intercept - 0.2) < 1e-9 && abs(f.slope - 0.15) < 1e-9 && abs(f.r2 - 1) < 1e-9)
        #expect(f.time(distance: 300, width: 92) < f.time(distance: 300, width: 44))
        #expect(FittsModel(difficulty: [2, 2, 2], time: [1, 2, 3]) == nil)
        #expect(FittsModel.difficulty(distance: 100, width: 0) == 0)
    }
}

@Suite struct DetectionTests {
    @Test func quantileInvertsTheNormal() {
        for p in stride(from: 0.0005, to: 1, by: 0.0005) { #expect(abs(Normal.cdf(Normal.quantile(p)) - p) < 1e-12) }
        #expect(abs(Normal.quantile(0.975) - 1.959963984540054) < 1e-9)
    }

    @Test func suspicionOfEverythingIsNotSkill() {
        var paranoid = DetectionScore(), skilled = DetectionScore()
        for i in 0..<12 {
            paranoid.record(deservedCheck: i % 2 == 0, choseToCheck: true)
            skilled.record(deservedCheck: i % 2 == 0, choseToCheck: i % 2 == 0)
        }
        #expect(abs(paranoid.sensitivity!) < 1e-9 && paranoid.bias! < -1)
        #expect(skilled.sensitivity! > 2.5 && abs(skilled.bias!) < 1e-9 && skilled.sensitivity!.isFinite)
    }

    @Test func needsBothKinds() {
        var s = DetectionScore()
        s.record(deservedCheck: true, choseToCheck: true)
        #expect(s.sensitivity == nil && s.bias == nil)
    }
}
