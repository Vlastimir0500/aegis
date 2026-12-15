import Foundation
import Testing
@testable import AEGISCore

@Suite struct MessageContinuityTests {
    let checker = MessageChecker()

    @Test func repeatedAddressesKeepTheFirstAndDoNotHideAnotherClue() {
        let repeated = String(repeating: "x.com/ X.COM/ ", count: 300)
        let result = checker.assess(repeated + "apple.com.account-help.example/verify")
        #expect(result.links.map(\.original) == ["x.com/", "apple.com.account-help.example/verify"])
        #expect(result.links.last?.findings.contains { $0.sign == .borrowedName } == true)
        #expect(!result.wasTruncated)
    }

    @Test func paymentQuoteKeepsTheWholeAmount() throws {
        for (request, amount) in [("Pay the", "$1.99"), ("Send", "£1,240.50"),
                                  ("Transfer", "€12,50"), ("Wire", "$300")] {
            let message = "\(request) \(amount)."
            let result = checker.assess(message)
            let quote = try #require(result.cues.first { $0.kind == .payment }?.quote)
            #expect(quote.hasSuffix(amount))
            #expect(!result.spokenSummary.contains(amount))
        }
    }

    @Test func partialResultsAreExplicitEvenWhenNoCluesAppear() throws {
        let limit = String(repeating: "a", count: CueDetector.maximumLength)
        let exact = checker.assess(limit)
        #expect(!exact.wasTruncated)
        #expect(exact.coverageNote == nil)
        let partial = checker.assess(limit + " more")
        #expect(partial.wasTruncated)
        #expect(partial.text == limit)
        #expect(partial.concern == .noSignsFound)
        let note = try #require(partial.coverageNote)
        #expect(note.contains("first part"))
        #expect(partial.spokenSummary.hasPrefix(note))
    }

    @Test func complexCharactersAndCompatibilityExpansionsStayBounded() {
        // Seven Unicode scalars can display as one family emoji. The second
        // example is a single ligature which expands under compatibility folding.
        for text in [String(repeating: "👩‍👩‍👧‍👧", count: 3_000), String(repeating: "\u{FDFA}", count: 2_000)] {
            let result = checker.assess(text)
            #expect(result.wasTruncated)
            #expect(result.text.unicodeScalars.count <= CueDetector.maximumScalars)
            #expect(result.coverageNote != nil)
        }
    }

    @Test func directionalFormattingStaysOutOfDisplayedQuotes() {
        let raw = "\u{2067}مرحباً\u{2069} \u{202E}See you at noon.\u{202C} \u{2066}garden.example\u{2069}"
        let result = checker.assess(raw)
        #expect(result.text == "مرحباً See you at noon. garden.example")
        #expect(result.links.map(\.original) == ["garden.example"])
        #expect(result.cues.map(\.quote) == ["garden.example"])
        #expect(!result.wasTruncated)
    }

    @Test func checkerAndSeparatePracticeToolsAgree() {
        let detector = CueDetector(), inspector = LinkInspector()
        for message in ScenarioLibrary.messages + [Story.message] {
            let result = checker.assess(message.text)
            #expect(result.cues == detector.cues(in: message.text))
            #expect(result.links == inspector.links(in: message.text))
            for cue in result.cues {
                #expect(result.text.contains(cue.quote))
                #expect(result.spokenSummary.contains(cue.kind.title))
            }
            #expect(result.spokenSummary.contains(result.concern.advice))
        }
        let spoken = checker.assess(Story.message.text).spokenSummary
        #expect(!spoken.contains("7714"))
        #expect(!spoken.contains("wrenfield-fee.example"))
    }

    @Test func addressLimitAppearsInSpeechAndText() throws {
        let count = LinkInspector.maximumLinks
        let text = (0...count).map { "garden\($0).example" }.joined(separator: " ")
        let result = checker.assess(text)
        #expect(result.links.count == count)
        let note = try #require(result.coverageNote)
        #expect(note.contains(String(count)))
        #expect(result.spokenSummary.hasPrefix(note))
    }

    @Test func strongestAddressClueComesFirstAndIsSpokenOnce() {
        var result = checker.assess("")
        func address(_ name: String, signs: [LinkSign]) -> LinkAnalysis {
            LinkAnalysis(original: name, prefix: "", destination: name,
                         findings: signs.map { LinkFinding(sign: $0, detail: name) })
        }
        result.links = [address("one.example", signs: [.manyParts]),
                        address("two.example", signs: [.manyParts, .disguisedLetters]),
                        address("three.example", signs: [.disguisedLetters])]
        let signs = result.linkFindings.map { $0.finding.sign }
        #expect(signs == [.disguisedLetters, .disguisedLetters, .manyParts])
        #expect(result.spokenSummary.components(separatedBy: LinkSign.disguisedLetters.title).count == 2)
        #expect(!result.spokenSummary.contains(".example"))
    }

    @Test func urgentRecoveryStepsComeBeforeOptionalPersonalContact() {
        for situation in Mishap.allCases {
            let steps = situation.steps
            let contacts = steps.filter { $0.contactsTrustedPerson }
            #expect(contacts.count == 1)
            #expect(steps.last?.contactsTrustedPerson == true)
        }
        #expect(Mishap.paidByCard.steps.count == 5)
        #expect(Mishap.paidOtherWay.steps.contains { $0.title.contains("cash") })
        #expect(Mishap.sharedDetails.steps.first?.title.contains("bank") == true)
        #expect(!TrustedPerson(name: " \n", phone: "5550100").isComplete)
    }
}
