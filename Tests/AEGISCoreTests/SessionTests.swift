import Foundation
import Testing
@testable import AEGISCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func enterAmount(_ s: inout RehearsalSession, _ t: Double) {
    if let a = s.step.amount { for c in String(a) { s.type(c.wholeNumberValue!, t) } }
}

/// Completes a rehearsal correctly. `waits` lets planned help arrive first.
@discardableResult
private func complete(_ id: ScenarioID, _ v: Variation, _ l: inout Learner, waits: Bool = false, date: Date = t0) -> RehearsalSession {
    var s = RehearsalSession(id, variation: v, learner: l, now: 0, date: date), t = 0.0
    while !s.isFinished {
        t += 1
        if waits { for _ in 0..<300 where s.delivered < s.plan.level { t += 0.5; s.tick(t) } }
        enterAmount(&s, t)
        _ = s.choose(s.step.goalControl!.id, t)
    }
    l = s.learner
    return s
}

@Suite struct SessionTests {
    @Test(arguments: ScenarioID.allCases) func everyVariationCanBeCompleted(id: ScenarioID) {
        for v in Variation.all {
            var l = Learner()
            let s = complete(id, v, &l)
            #expect(s.outcome == .completed && l.records.count == 1 && s.records.count == s.rehearsal.steps.count)
        }
    }

    @Test func actingBeforeHelpArrivesCountsAsAlone() {
        var l = Learner()
        let s = complete(.videoCall, .first, &l)
        #expect(s.plannedLevels.first == .demonstration && s.records.allSatisfy { $0.help == .independent })
    }

    @Test func waitingForHelpIsRecordedAsHelpNotFailure() {
        var l = Learner()
        let s = complete(.videoCall, .first, &l, waits: true)
        #expect(s.records.first?.help == .demonstration)
        #expect(l.belief(.findTheStart).mastery(.practiced) > SkillBelief().mastery(.practiced))
    }

    /// The defining moment, produced by the engine rather than scripted.
    @Test func helpFadesForSomeoneWhoWaitsForEveryHint() {
        var l = Learner(), totals: [Int] = []
        for i in 0..<25 {
            let s = complete(.sendMoney, .first, &l, waits: true, date: t0 + Double(i) * 60)
            totals.append(s.plannedLevels.reduce(0) { $0 + $1.rawValue })
        }
        #expect(totals.first! >= 12 && totals.last! == 0, "\(totals)")
    }

    @Test func helpReturnsOnANewLayoutThenFadesAgain() {
        var l = Learner()
        for _ in 0..<4 { complete(.sendMoney, .first, &l) }
        func level(_ v: Variation) -> Int { RehearsalSession(.sendMoney, variation: v, learner: l, now: 0, date: t0).plan.level.rawValue }
        let new = Variation(layout: 1, wording: 1)
        let before = level(new)
        #expect(before > level(.first), "\(before) vs \(level(.first))")
        for _ in 0..<4 { complete(.sendMoney, new, &l) }
        #expect(level(Variation(layout: 2, wording: 2)) < before, "a third layout needs less help than the second did")
    }

    @Test func errorBringsHelpAndNeverAdvances() {
        var s = RehearsalSession(.sendMoney, variation: .first, learner: Learner(), now: 0, date: t0)
        let off = s.step.controls.first { !$0.isGoal }!
        guard case .tryAgain(let text) = s.choose(off.id, 1) else { Issue.record("expected a correction"); return }
        #expect(!text.isEmpty && s.stepIndex == 0 && s.delivered > .independent)
        let belief = s.learner.belief(.findTheStart)
        _ = s.choose(off.id, 2)
        #expect(s.learner.belief(.findTheStart) == belief, "only the first action is evidence")
    }

    @Test func keypadWaitsForTheRightAmount() {
        var s = RehearsalSession(.sendMoney, variation: Variation(flow: 1), learner: Learner(), now: 0, date: t0)
        _ = s.choose("pay", 1)
        #expect(s.step.kind == .keypad && s.nextDigit == 2)
        s.type(0, 2); #expect(s.entry.isEmpty, "no leading zero")
        s.type(2, 2); #expect(s.nextDigit == 5)
        s.type(9, 2); #expect(s.entryNeedsErasing && s.nextDigit == nil)
        if case .tryAgain = s.choose("next", 3) {} else { Issue.record("29 is not 25") }
        s.erase(4); s.type(5, 4); #expect(s.nextDigit == nil && !s.entryNeedsErasing)
        #expect(s.choose("next", 5) == .advanced)
    }

    @Test func slipOnReviewMustBeNoticed() {
        let review = ScenarioLibrary.make(.sendMoney, Variation(layout: 1)).steps.first { $0.id == "review" }!
        #expect(review.goalControl?.id == "different" && review.facts.contains(Fact("Amount", "$250")))
    }

    @Test func stoppingIsNeutral() {
        var s = RehearsalSession(.payBill, variation: .first, learner: Learner(), now: 0, date: t0)
        _ = s.choose(s.step.goalControl!.id, 1)
        let before = s.learner.beliefs
        s.stop()
        #expect(s.outcome == .stopped && s.learner.practiced[.payBill] == nil)
        #expect(s.learner.beliefs.mapValues(\.state) == before.mapValues(\.state))
        #expect(s.records.count == s.rehearsal.steps.count)
        #expect(IndependenceIndex.score(s.learner.records[0]) < 0.5)
        s.stop()
        #expect(s.learner.records.count == 1)
        #expect(s.choose("anything", 9) == .ignored)
    }

    @Test func helpIsAlwaysGrantedAndSaturates() {
        var s = RehearsalSession(.payBill, variation: .first, learner: Learner(), now: 0, date: t0)
        #expect((0..<5).map { s.requestHelp(Double($0)).rawValue } == [1, 2, 3, 3, 3])
    }

    @Test func independentStepsOnlyOfferHelp() {
        var l = Learner()
        for _ in 0..<12 { complete(.videoCall, .first, &l) }
        var s = RehearsalSession(.videoCall, variation: .first, learner: l, now: 0, date: t0)
        #expect(s.plan.level == .independent)
        for t in 1...500 { #expect(s.tick(Double(t)) == nil) }
        #expect(s.isOfferingHint && s.delivered == .independent)
        s.noteActivity(501)
        #expect(!s.isOfferingHint)
    }

    @Test func rememberedPlaceIsRecognized() {
        var l = Learner()
        for _ in 0..<4 { complete(.sendMoney, .first, &l) }
        let v = Variation(layout: 1)
        func memorizedAfterTapping(slot: Int) -> Double {
            var s = RehearsalSession(.sendMoney, variation: v, learner: l, now: 0, date: t0)
            _ = s.choose(s.step.controls[slot].id, 1)
            return s.learner.belief(.findTheStart).state.memorized
        }
        let oldSlot = ScenarioLibrary.make(.sendMoney).steps[0].goalSlot!
        let goal = ScenarioLibrary.make(.sendMoney, v).steps[0].goalSlot!
        let other = (0..<4).first { $0 != oldSlot && $0 != goal }!
        #expect(memorizedAfterTapping(slot: oldSlot) > memorizedAfterTapping(slot: other))
    }

    @Test func explanationsMatchWhatTheEngineDid() {
        var l = Learner(), steppedBack = 0
        for run in 0..<12 {
            let before = l
            let s = complete(.videoCall, .first, &l, date: t0 + Double(run) * 3_600)
            // Where each skill stood: before this session, or, for a brand-new
            // skill, the first level planned in it.
            for skill in Set(s.rehearsal.steps.map(\.skill)) {
                let first = s.rehearsal.steps.firstIndex { $0.skill == skill }!
                let start = before.policies[skill]?.practiced.level ?? s.plannedLevels[first]
                let end = l.policies[skill]!.practiced.level!
                let told = s.helpChanges.filter { $0.skill == skill }
                // Every net change is explained once, and nothing else is.
                #expect(told == (start == end ? [] : [HelpChange(skill: skill, from: start, to: end)]))
                steppedBack += told.contains(where: \.isSteppingBack) ? 1 : 0
            }
        }
        #expect(steppedBack > 0)
    }

    @Test func returningHelpIsExplainedAsStayingCloser() {
        var l = Learner()
        for _ in 0..<10 { complete(.sendMoney, .first, &l) }
        var changes: [HelpChange] = []
        for _ in 0..<4 {
            var s = RehearsalSession(.sendMoney, variation: .first, learner: l, now: 0, date: t0), t = 0.0
            while !s.isFinished {
                t += 1
                if s.step.skill == .choosePerson { _ = s.choose(s.step.controls.first { !$0.isGoal }!.id, t) }
                enterAmount(&s, t)
                _ = s.choose(s.step.goalControl!.id, t)
            }
            l = s.learner
            changes += s.helpChanges.filter { $0.skill == .choosePerson }
        }
        #expect(changes.contains { !$0.isSteppingBack && $0.reason.contains("closer") })
    }

    @Test func suggestionRotatesAndIgnoresStoppedRehearsals() {
        var l = Learner()
        for (i, expected) in (ScenarioID.allCases + ScenarioID.allCases).enumerated() {
            #expect(l.suggestion == expected)
            var stopped = RehearsalSession(expected, variation: .first, learner: l, now: 0, date: t0 + Double(i) * 3_600)
            stopped.stop()
            #expect(stopped.learner.suggestion == expected)
            complete(expected, .first, &l, date: t0 + Double(i) * 3_600)
        }
    }

    @Test func skillsCarryAcrossScenarios() {
        var l = Learner()
        for _ in 0..<5 { complete(.sendMoney, .first, &l) }
        let s = RehearsalSession(.payBill, variation: .first, learner: l, now: 0, date: t0)
        #expect(l.familiarity(of: .checkDetails, scenario: .payBill, variation: .first) == .unfamiliar)
        #expect(s.plan.level < .demonstration)
    }

    @Test func retentionGapIsMeasured() {
        var l = Learner()
        complete(.videoCall, .first, &l)
        complete(.videoCall, .first, &l, date: t0 + 3 * 86_400)
        #expect(l.records[0].daysSinceLast == nil && abs(l.records[1].daysSinceLast! - 3) < 1e-9)
        #expect(l.independence().retained != nil)
    }

    /// Random tapping, waiting, asking, and stopping must never break an invariant.
    @Test(arguments: 0..<300) func randomUseNeverBreaks(seed: Int) {
        var r = SeededGenerator(seed: UInt64(seed)), l = Learner(), date = t0
        for _ in 0..<8 {
            let id = ScenarioID.allCases.randomElement(using: &r)!
            date += r.unit() * 10 * 86_400
            var s = RehearsalSession(id, variation: l.nextVariation(for: id, at: date, seed: r.next()), learner: l, now: 0, date: date)
            var t = 0.0, n = 0
            while !s.isFinished, n < 400 {
                n += 1
                t += r.unit() * 8
                switch Int.random(in: 0..<40, using: &r) {
                case 0: s.stop()
                case 1...4: s.requestHelp(t)
                case 5...12: s.tick(t)
                case 13...18: s.type(Int.random(in: -2...12, using: &r), t)
                case 19: s.erase(t)
                case 20...28:
                    while s.entryNeedsErasing { s.erase(t) }
                    while let d = s.nextDigit { s.type(d, t) }
                    _ = s.choose(s.step.goalControl!.id, t)
                default: _ = s.choose(s.step.controls.randomElement(using: &r)!.id, t)
                }
                #expect(s.stepIndex < s.rehearsal.steps.count)
            }
            s.stop()
            #expect(s.records.count == s.rehearsal.steps.count)
            l = s.learner
        }
        #expect(l.records.count == 8 && (0...1).contains(l.independence().index))
        #expect((try? JSONDecoder().decode(Learner.self, from: JSONEncoder().encode(l))) == l)
    }

    // MARK: The guided story

    /// Plays the story's short rehearsals. Returns planned help per run.
    private func story(opening: Opening, secondsPerStep: Double, errs: Bool = false) -> ([[Int]], Learner) {
        var l = Learner(), plans: [[Int]] = []
        for (i, v) in Story.variations.enumerated() {
            var s = RehearsalSession(Story.scenario, variation: v, learner: l, now: 0, date: t0 + Double(i) * 30, opening: opening, only: Story.steps)
            #expect(s.rehearsal.steps.count == Story.steps.count)
            var t = 0.0
            while !s.isFinished {
                var waited = 0.0
                while waited < secondsPerStep { waited += 0.5; t += 0.5; s.tick(t) }
                if errs { _ = s.choose(s.step.controls.first { !$0.isGoal }!.id, t) }
                _ = s.choose(s.step.goalControl!.id, t)
            }
            plans.append(s.plannedLevels.map(\.rawValue))
            l = s.learner
        }
        return (plans, l)
    }

    @Test func storyHelpDisappearsForSomeoneWhoManagesAlone() {
        let (plans, l) = story(opening: .letMeTryFirst, secondsPerStep: 5)
        #expect(plans.first!.allSatisfy { $0 == 3 }, "\(plans)")
        #expect(plans.last!.allSatisfy { $0 == 0 }, "\(plans)")
        #expect(l.independence().retained == nil && l.independence().index <= 0.8 + 1e-9)
    }

    @Test func storyHelpStaysForSomeoneWhoNeedsIt() {
        let (plans, l) = story(opening: .showMeFirst, secondsPerStep: 20)
        #expect(plans.last!.reduce(0, +) > 0, "\(plans)")
        let (stuck, m) = story(opening: .letMeTryFirst, secondsPerStep: 5, errs: true)
        #expect(stuck.last!.allSatisfy { $0 == 3 }, "\(stuck)")
        #expect(m.independence().index < l.independence().index)
    }
}
