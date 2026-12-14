import Foundation
import Testing
@testable import AEGISCore

@Suite struct PolicyTests {
    private func run(_ outcomes: [Bool], stakes: Stakes = .ordinary) -> [AssistanceLevel] {
        var b = SkillBelief(), p = ScaffoldingPolicy()
        return outcomes.map { right in
            let l = p.nextLevel(for: b, on: .practiced, stakes: stakes)
            b.observe(right ? .success(l) : .error(l, atRememberedPlace: false), on: .practiced)
            p.recordAttempt(on: .practiced, error: !right)
            return l
        }
    }

    @Test func newcomersBeginWithFullHelp() { #expect(run([true]) == [.demonstration]) }

    @Test func withdrawsOneLevelAtATime() {
        let l = run(Array(repeating: true, count: 25))
        for (a, b) in zip(l, l.dropFirst()) { #expect(a.rawValue - b.rawValue <= 1 && b <= a) }
        #expect(l.last == .independent)
    }

    @Test func helpReturnsAfterRepeatedErrors() {
        let l = run(Array(repeating: true, count: 20) + Array(repeating: false, count: 8))
        #expect(l[19] == .independent && l.last! > .independent)
    }

    @Test func twoErrorsInARowAlwaysBringHelpBack() {
        for successes in [10, 30, 100] {
            let l = run(Array(repeating: true, count: successes) + [false, false, true])
            #expect(l[successes - 1] == .independent && l.last! == .spoken, "after \(successes): \(l.suffix(4))")
        }
    }

    @Test func oneSlipAfterLongSuccessDoesNotPunish() {
        let l = run(Array(repeating: true, count: 20) + [false, true])
        #expect(l[21] == .independent)
    }

    @Test func costlyStepsNeedMoreEvidence() {
        let ordinary = run(Array(repeating: true, count: 30)).firstIndex(of: .independent)!
        let high = run(Array(repeating: true, count: 30), stakes: .high).firstIndex(of: .independent)!
        #expect(high >= ordinary)
    }

    /// Unreliable performance is the worst case for flipping back and forth.
    @Test(arguments: [0.5, 0.6, 0.7, 0.8, 0.9]) func doesNotOscillate(rate: Double) {
        var flips = 0, attempts = 0
        for seed in 0..<60 {
            var r = SeededGenerator(seed: UInt64(seed))
            let l = run((0..<100).map { _ in r.unit() < rate })
            var last = 0
            for (a, b) in zip(l, l.dropFirst()) where a != b {
                let d = b.rawValue - a.rawValue
                if last != 0, d.signum() != last.signum() { flips += 1 }
                last = d
            }
            attempts += 100
        }
        #expect(Double(flips) / Double(attempts) < 0.12, "\(Double(flips) / Double(attempts))")
    }

    @Test func newLayoutsDoNotDisturbPracticedOnes() {
        var b = SkillBelief(), p = ScaffoldingPolicy()
        for _ in 0..<20 {
            let l = p.nextLevel(for: b, on: .practiced, stakes: .ordinary)
            b.observe(.success(l), on: .practiced); p.recordAttempt(on: .practiced, error: false)
        }
        let before = p.practiced
        _ = p.nextLevel(for: b, on: .unfamiliar, stakes: .ordinary)
        #expect(p.practiced == before)
    }

    @Test func helpReturnsOnANewLayoutForSomeoneWhoOnlyRepeated() {
        var b = SkillBelief(), p = ScaffoldingPolicy()
        for _ in 0..<4 {
            _ = p.nextLevel(for: b, on: .practiced, stakes: .ordinary)
            b.observe(.success(.independent), on: .practiced); p.recordAttempt(on: .practiced, error: false)
        }
        let known = p.nextLevel(for: b, on: .practiced, stakes: .ordinary)
        let fresh = p.nextLevel(for: b, on: .unfamiliar, stakes: .ordinary)
        #expect(fresh > known, "\(known) → \(fresh)")
    }
}

@Suite struct PaceTests {
    @Test func adaptsToSlowAndFastPeople() {
        var slow = PaceModel(), fast = PaceModel()
        for _ in 0..<25 { slow.record(seconds: 25); fast.record(seconds: 2) }
        #expect(slow.patience > 25 && fast.patience < 6)
    }

    @Test func ignoresNonsense() {
        var p = PaceModel(); let before = p
        for x in [0, -3, .nan, .infinity, 4_000] { p.record(seconds: x) }
        #expect(p == before)
    }

    @Test func lessHelpAlwaysWaitsLonger() {
        for seconds in [1.0, 5, 20, 100] {
            var p = PaceModel()
            for _ in 0..<30 { p.record(seconds: seconds) }
            let waits = AssistanceLevel.allCases.map { ScaffoldingPolicy.plan(level: $0, pace: p).deliverAfter ?? .infinity }
            #expect(waits == waits.sorted(by: >))
        }
    }

    /// The central promise: the same taps at a fraction of the speed produce
    /// exactly the same beliefs.
    @Test func slownessNeverLowersMastery() {
        func practice(secondsPerStep: Double) -> Learner {
            var l = Learner()
            for i in 0..<6 {
                var s = RehearsalSession(.videoCall, variation: .first, learner: l, now: 0, date: Date(timeIntervalSince1970: Double(i)))
                var t = 0.0
                while !s.isFinished { t += secondsPerStep; _ = s.choose(s.step.goalControl!.id, t) }
                l = s.learner
            }
            return l
        }
        let quick = practice(secondsPerStep: 1), slow = practice(secondsPerStep: 300)
        for s in quick.beliefs.keys { #expect(quick.beliefs[s]!.state == slow.beliefs[s]!.state) }
        #expect(slow.pace.patience > quick.pace.patience)
    }
}
