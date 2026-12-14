import Foundation
import Testing
@testable import AEGISCore

private let day = 86_400.0
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

func randomEvidence(_ r: inout SeededGenerator) -> (Evidence, Familiarity) {
    let h = AssistanceLevel(rawValue: Int.random(in: 0...3, using: &r))!
    let e: Evidence = switch Int.random(in: 0...6, using: &r) {
    case 0...3: .success(h)
    case 4: .error(h, atRememberedPlace: true)
    case 5: .error(h, atRememberedPlace: false)
    default: .abandoned
    }
    return (e, Bool.random(using: &r) ? .practiced : .unfamiliar)
}

@Suite struct BeliefTests {
    @Test func startsCautious() {
        let b = SkillBelief()
        #expect(abs(b.state.sum - 1) < 1e-12)
        #expect(abs(b.mastery(.practiced) - 0.25) < 1e-12)
        #expect(abs(b.mastery(.unfamiliar) - 0.15) < 1e-12)
    }

    /// With one hypothesis and no surface memory, the model is classic BKT.
    /// The expected values are worked by hand from Corbett & Anderson's equations.
    @Test func reducesToClassicKnowledgeTracing() {
        var m = TracingModel()
        m.learnGrid = [0.15]; m.guessGrid = [0.15]; m.slipGrid = [0.1]
        m.prior = .init(new: 0.8, memorized: 0, understood: 0.2)
        m.surfaceShare = 0; m.lapse = 0
        var b = SkillBelief(model: m)
        b.observe(.success(.independent), on: .practiced)
        let post = 0.2 * 0.9 / (0.2 * 0.9 + 0.8 * 0.15)   // 0.6
        #expect(abs(b.mastery(.practiced) - (post + (1 - post) * 0.15)) < 1e-12)
        var c = SkillBelief(model: m)
        c.observe(.error(.independent, atRememberedPlace: false), on: .practiced)
        let postWrong = 0.2 * 0.1 / (0.2 * 0.1 + 0.8 * 0.85)
        #expect(abs(c.mastery(.practiced) - (postWrong + (1 - postWrong) * 0.15)) < 1e-12)
    }

    @Test(arguments: 0..<200) func staysAProbability(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed))
        var b = SkillBelief(), date = t0
        for _ in 0..<150 {
            let (e, f) = randomEvidence(&r)
            date += r.unit() * 40 * day
            b.observe(e, on: f, at: date)
            let s = b.state
            #expect(abs(s.sum - 1) < 1e-9)
            #expect(min(s.new, s.memorized, s.understood) >= 0)
            #expect(abs(b.hypotheses.reduce(0) { $0 + $1.weight } - 1) < 1e-9)
            for f in [Familiarity.practiced, .unfamiliar] {
                #expect((0...1).contains(b.mastery(f)) && (0...1).contains(b.cautiousMastery(f)))
            }
            #expect(b.mastery(.unfamiliar) <= b.mastery(.practiced) + 1e-12)
            #expect((1...180).contains(b.halfLife))
        }
    }

    /// Less help before a success must never be weaker evidence of skill.
    @Test(arguments: 0..<100) func successWithLessHelpIsStrongerEvidence(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed) &+ 900)
        var b = SkillBelief()
        for _ in 0..<Int.random(in: 0...20, using: &r) { let (e, f) = randomEvidence(&r); b.observe(e, on: f) }
        for f in [Familiarity.practiced, .unfamiliar] {
            let after = AssistanceLevel.allCases.map { h -> Double in var c = b; c.observe(.success(h), on: f); return c.mastery(f) }
            #expect(after[0] >= after[1] - 1e-9 && after[1] >= after[2] - 1e-9 && after[2] >= after[3] - 1e-9, "\(after)")
        }
    }

    @Test(arguments: 0..<100) func helpIsNotFailureAndErrorsNeverBeatSuccess(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed) &+ 5_000)
        var b = SkillBelief()
        for _ in 0..<Int.random(in: 0...25, using: &r) { let (e, f) = randomEvidence(&r); b.observe(e, on: f) }
        for f in [Familiarity.practiced, .unfamiliar] {
            for h in AssistanceLevel.allCases {
                var good = b, bad = b
                good.observe(.success(h), on: f)
                bad.observe(.error(h, atRememberedPlace: false), on: f)
                // Helped success may only cost the model's built-in 1% lapse.
                #expect(good.mastery(f) >= b.mastery(f) * (1 - b.model.lapse) - 1e-9)
                #expect(good.mastery(f) >= bad.mastery(f) - 1e-9)
            }
        }
    }

    @Test func abandoningChangesNothing() {
        var b = SkillBelief()
        b.observe(.success(.independent), on: .practiced)
        let before = b
        b.observe(.abandoned, on: .practiced)
        #expect(b == before)
    }

    /// Practice on one layout cannot show understanding, however much of it there is.
    @Test func repetitionAloneDoesNotProveUnderstanding() {
        var b = SkillBelief()
        for _ in 0..<6 { b.observe(.success(.independent), on: .practiced) }
        #expect(b.mastery(.practiced) > 0.9)
        #expect(b.mastery(.unfamiliar) < b.mastery(.practiced) - 0.15)
        #expect(!b.hasShownTransfer)
    }

    @Test func unfamiliarSuccessSeparatesUnderstandingFromMemory() {
        var b = SkillBelief()
        for _ in 0..<4 { b.observe(.success(.independent), on: .practiced) }
        var transfers = b, memorizer = b
        transfers.observe(.success(.independent), on: .unfamiliar)
        memorizer.observe(.error(.independent, atRememberedPlace: true), on: .unfamiliar)
        #expect(transfers.mastery(.unfamiliar) > b.mastery(.unfamiliar))
        #expect(memorizer.mastery(.unfamiliar) < b.mastery(.unfamiliar))
        #expect(memorizer.mastery(.practiced) > 0.6, "they still know the practiced layout")
        #expect(transfers.hasShownTransfer)
    }

    @Test func tappingTheOldPlacePointsToMemorizing() {
        var b = SkillBelief()
        for _ in 0..<4 { b.observe(.success(.independent), on: .practiced) }
        var old = b, elsewhere = b
        old.observe(.error(.independent, atRememberedPlace: true), on: .unfamiliar)
        elsewhere.observe(.error(.independent, atRememberedPlace: false), on: .unfamiliar)
        #expect(old.state.memorized > elsewhere.state.memorized)
    }

    @Test func cautiousEstimateClosesInWithEvidence() {
        var b = SkillBelief()
        b.observe(.success(.independent), on: .practiced)
        let early = b.mastery(.practiced) - b.cautiousMastery(.practiced)
        for _ in 0..<10 { b.observe(.success(.independent), on: .practiced) }
        let late = b.mastery(.practiced) - b.cautiousMastery(.practiced)
        #expect(early > 0.03 && late < early)
    }

    @Test(arguments: 0..<50) func forgettingIsMonotoneAndComposes(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed))
        var b = SkillBelief()
        for _ in 0..<12 { let (e, f) = randomEvidence(&r); b.observe(e, on: f, at: t0) }
        let a = r.unit() * 30, c = r.unit() * 30
        var once = b, twice = b
        once.decay(to: t0 + (a + c) * day)
        twice.decay(to: t0 + a * day); twice.decay(to: t0 + (a + c) * day)
        #expect(abs(once.mastery(.unfamiliar) - twice.mastery(.unfamiliar)) < 1e-9)
        #expect(abs(once.mastery(.practiced) - twice.mastery(.practiced)) < 1e-9)
        #expect(once.mastery(.practiced) <= b.mastery(.practiced) + 1e-12)
        #expect(once.mastery(.unfamiliar) <= b.mastery(.unfamiliar) + 1e-12)
    }

    @Test func clockMovingBackwardsIsHarmless() {
        var b = SkillBelief()
        b.observe(.success(.independent), on: .practiced, at: t0)
        let before = b
        b.decay(to: t0 - 400 * day)
        #expect(b == before)
    }

    @Test func spacedRetrievalLengthensMemoryMoreThanCramming() {
        var spaced = SkillBelief(), crammed = SkillBelief()
        for i in 0..<4 {
            spaced.observe(.success(.independent), on: .practiced, at: t0 + Double(i) * 7 * day)
            crammed.observe(.success(.independent), on: .practiced, at: t0 + Double(i) * 60)
        }
        #expect(spaced.halfLife > 2 * crammed.halfLife)
    }

    @Test func survivesExtremeRunsAndCanStillChangeItsMind() {
        for kind in [Evidence.success(.independent), .error(.demonstration, atRememberedPlace: true)] {
            var b = SkillBelief()
            for _ in 0..<20_000 { b.observe(kind, on: .unfamiliar) }
            #expect(b.mastery(.unfamiliar).isFinite && abs(b.state.sum - 1) < 1e-9)
            let before = b.mastery(.unfamiliar)
            let opposite: Evidence = kind == .success(.independent) ? .error(.independent, atRememberedPlace: false) : .success(.independent)
            for _ in 0..<8 { b.observe(opposite, on: .unfamiliar) }
            #expect(abs(b.mastery(.unfamiliar) - before) > 0.05, "\(kind): \(before) → \(b.mastery(.unfamiliar))")
        }
    }

    @Test func savesAndRestoresExactly() throws {
        var l = Learner()
        l.beliefs[.checkDetails] = SkillBelief()
        l.beliefs[.checkDetails]!.observe(.success(.spoken), on: .practiced, at: t0)
        let copy = try JSONDecoder().decode(Learner.self, from: JSONEncoder().encode(l))
        #expect(copy == l)
    }
}

/// Section 8 of the original report, implemented literally, to document why it
/// was replaced. See docs/RESEARCH_AUDIT.md.
@Suite struct OriginalReportTests {
    static func update(_ p: Double, right: Bool) -> Double {
        let post = right ? p * 0.9 / (p * 0.9 + (1 - p) * 0.15) : p * 0.1 / (p * 0.1 + (1 - p) * 0.85)
        return post + (1 - post) * 0.15
    }

    /// Someone who waits for the demonstration and then does every step
    /// correctly is scored "wrong" each time and can never leave level 3.
    @Test func treatingHelpAsFailureTrapsLearnersAtFullHelp() {
        var p = 0.2
        for _ in 0..<1_000 {
            #expect(p < 0.30, "the report's threshold for leaving level 3")
            p = Self.update(p, right: false)
        }
        #expect(abs(p - 0.17) < 0.01)
    }

    @Test func correctedModelReleasesTheSamePerson() {
        var b = SkillBelief(), policy = ScaffoldingPolicy()
        var levels: [AssistanceLevel] = []
        for _ in 0..<30 {
            let level = policy.nextLevel(for: b, on: .practiced, stakes: .ordinary)
            levels.append(level)
            b.observe(.success(level), on: .practiced)
            policy.recordAttempt(on: .practiced, error: false)
        }
        #expect(levels.first == .demonstration)
        #expect(levels.last == .independent, "\(levels.map(\.rawValue))")
    }

    @Test func originalIndexRewardsGivingUp() {
        let helpUsed = [0, 0, 0, 0, 0]  // stopped at once, so no help was used
        #expect(1 - Double(helpUsed.reduce(0, +)) / (3 * 5) == 1)
    }
}
