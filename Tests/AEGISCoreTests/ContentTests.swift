import Foundation
import Testing
@testable import AEGISCore

@Suite struct ContentTests {
    @Test(arguments: ScenarioID.allCases) func everyVariationIsWellFormed(id: ScenarioID) {
        for v in Variation.all {
            let r = ScenarioLibrary.make(id, v)
            #expect(Set(r.steps.map(\.id)).count == r.steps.count)
            for s in r.steps {
                let place = "\(id) \(v.key) \(s.id)"
                #expect(s.controls.count { $0.isGoal } == 1, "\(place): exactly one goal")
                #expect(Set(s.controls.map(\.id)).count == s.controls.count, "\(place): unique ids")
                #expect(Set(s.controls.map { $0.label + ($0.detail ?? "") }).count == s.controls.count, "\(place): unique labels")
                #expect(s.kind == .keypad ? s.amount != nil : s.controls.count >= 3, "\(place): a real choice")
                for c in s.controls where !c.isGoal { #expect(!c.correction.isEmpty, "\(place): \(c.id) has a calm explanation") }
                #expect(!s.goal.isEmpty && !s.hint.isEmpty && !s.heading.isEmpty)
            }
        }
    }

    @Test(arguments: ScenarioID.allCases) func variationsKeepTheSkillsButMoveTheGoal(id: ScenarioID) {
        let base = ScenarioLibrary.make(id)
        for v in Variation.all where v.layout != 0 && v.flow == 0 && v.wording == 0 {
            let r = ScenarioLibrary.make(id, v)
            #expect(r.steps.map(\.skill) == base.steps.map(\.skill))
            // Messages keep their reading order, and a planted slip changes the goal on purpose.
            for (a, b) in zip(base.steps, r.steps)
            where ![.keypad, .message].contains(a.kind) && a.goalControl?.id == b.goalControl?.id {
                #expect(a.goalSlot != b.goalSlot, "\(id) \(v.key) \(a.id)")
            }
        }
    }

    private func everyString() -> Set<String> {
        var text: Set<String> = []
        for id in ScenarioID.allCases {
            for v in Variation.all {
                let r = ScenarioLibrary.make(id, v)
                text.formUnion([r.brand, r.introduction, r.closing])
                for s in r.steps {
                    text.formUnion([s.goal, s.hint, s.heading])
                    text.formUnion(s.controls.flatMap { [$0.label, $0.detail ?? "", $0.correction] })
                    text.formUnion(s.facts.flatMap { [$0.label, $0.value] })
                }
            }
        }
        return text
    }

    @Test func languageIsRespectfulAndLinksGoNowhere() {
        let banned = ["wrong", "failed", "failure", "easy mode", "elderly", "senior", "silly", "stupid", "careless", "definitely", "scam"]
        let domain = try! NSRegularExpression(pattern: #"\b[a-z0-9-]+\.(com|net|org|co|info|gov)\b"#)
        for t in everyString() {
            for b in banned { #expect(!t.lowercased().contains(b), "“\(t)” contains “\(b)”") }
            #expect(domain.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) == nil, "real domain in “\(t)”")
        }
    }

    @Test func hintsNeverMentionPosition() {
        for id in ScenarioID.allCases {
            for v in Variation.all {
                for s in ScenarioLibrary.make(id, v).steps {
                    for w in ["on the left", "right side", "bottom", "top right", "first button", "corner"] {
                        #expect(!s.hint.lowercased().contains(w), "\(s.hint)")
                    }
                }
            }
        }
    }

    @Test func drillIsBalancedAndReproducible() {
        #expect(ScenarioLibrary.messages.count { $0.deservesCheck } * 2 == ScenarioLibrary.messages.count)
        let d = ScenarioLibrary.drill(count: 8, seed: 4)
        #expect(d.count == 8 && d.count { $0.deservesCheck } == 4 && d == ScenarioLibrary.drill(count: 8, seed: 4))
        #expect(d != ScenarioLibrary.drill(count: 8, seed: 5))
    }
}

@Suite struct VariationTests {
    @Test func distanceIsAMetric() {
        let all = Variation.all
        #expect(Set(all.map(\.key)).count == 81)
        var broken = 0
        for a in all {
            for b in all {
                let d = a.distance(to: b)
                if d != b.distance(to: a) || d > 1 + 1e-12 || (d == 0) != (a == b) { broken += 1 }
                for c in all where a.distance(to: c) > d + b.distance(to: c) + 1e-12 { broken += 1 }
            }
        }
        #expect(broken == 0)
    }

    @Test func wrapsAnyInteger() { #expect(Variation.all.contains(Variation(layout: -1, wording: 5, flow: .min, brand: 3))) }

    @Test func plannerRepeatsThenVaries() {
        #expect(VariationPlanner.next(practiced: [], practicedMastery: 0.9, understanding: 0.9, seed: 1) == .first)
        #expect(VariationPlanner.next(practiced: [.first], practicedMastery: 0.3, understanding: 0.2, seed: 1) == .first)
        let near = VariationPlanner.next(practiced: [.first], practicedMastery: 0.7, understanding: 0, seed: 1)
        let far = VariationPlanner.next(practiced: [.first], practicedMastery: 0.9, understanding: 1, seed: 1)
        #expect(near != .first && near.layout != 0)
        #expect(far.distance(to: .first) > near.distance(to: .first))
    }

    @Test func plannerCopesWhenEverythingHasBeenSeen() {
        #expect(VariationPlanner.next(practiced: Variation.all, practicedMastery: 1, understanding: 1, seed: 1) == Variation.all.last)
    }
}

@Suite struct CueTests {
    let d = CueDetector()
    private func kinds(_ s: String) -> Set<CueKind> { Set(d.cues(in: s).map(\.kind)) }

    @Test func findsEachKind() {
        #expect(kinds("Act now, your account has been suspended").contains(.urgency))
        #expect(kinds("Please pay the $1.99 redelivery fee").contains(.payment))
        #expect(kinds("Reply with the 6-digit code").contains(.credentials))
        #expect(kinds("This is your bank's fraud department").contains(.impersonation))
        #expect(kinds("See wrenfield-fee.example/pay").contains(.link))
        #expect(kinds("Please don’t tell your son").contains(.secrecy))
    }

    @Test func staysQuietOnEverydayMessages() {
        for t in ["Running late, see you at 6", "I’ll send the photos tonight", "Your code review is done", "Dinner was $25, no rush",
                  "The pin on the map is off", "Meeting moved to 3.30pm", "", "   \n "] {
            #expect(d.cues(in: t).isEmpty, "\(t): \(d.cues(in: t))")
        }
    }

    @Test func resistsDisguisedText() {
        #expect(kinds("Ａｃｔ ｎｏｗ").contains(.urgency))
        #expect(kinds("act\u{200B} now").contains(.urgency))
        #expect(kinds("Reply with the\n6-digit code").contains(.credentials), "line breaks from text recognition")
    }

    @Test func quotesTheMessageItself() {
        let t = "Hello. Pay with gift cards today."
        let found = d.cues(in: t)
        #expect(!found.isEmpty)
        for c in found { #expect(t.lowercased().contains(c.quote.lowercased())) }
    }

    @Test func neverGivesAVerdict() {
        for k in CueKind.allCases {
            for w in ["scam", "fraud", "safe", "danger", "fake"] { #expect(!(k.title + k.explanation).lowercased().contains(w)) }
        }
    }

    @Test func boundedWorkOnHugeOrHostileInput() {
        let start = ContinuousClock.now
        _ = d.cues(in: String(repeating: "pay send transfer confirm ", count: 40_000))
        _ = d.cues(in: String(repeating: "a-", count: 100_000) + "!")
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test func practiceMessagesHaveCuesExactlyWhenTheyDeserveACheck() {
        for m in ScenarioLibrary.messages {
            #expect(d.cues(in: m.text).isEmpty == !m.deservesCheck, "\(m.id): \(d.cues(in: m.text))")
        }
    }

    @Test func routesToRelevantPractice() {
        #expect(CueDetector.practice(for: d.cues(in: "Verify your account at x.example")) == .deliveryMessage)
        #expect(CueDetector.practice(for: []) == .unfamiliarScreen)
    }
}
