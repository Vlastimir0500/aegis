import Foundation
import Testing
@testable import AEGISCore

@Suite struct LinkTests {
    let i = LinkInspector()
    private func signs(_ s: String) -> Set<LinkSign> { Set(i.links(in: s).flatMap { $0.findings.map(\.sign) }) }

    @Test func separatesTheDecidingPart() throws {
        let a = try #require(i.analyze("https://apple.com.account-help.top/verify"))
        #expect(a.prefix == "apple.com.")
        #expect(a.destination == "account-help.top")
        #expect(a.findings.map(\.sign) == [.borrowedName])
        let b = try #require(i.analyze("www.royalmail.co.uk"))
        #expect(b.destination == "royalmail.co.uk" && b.findings.isEmpty)
    }

    @Test func findsEachSign() {
        #expect(signs("Log in at https://www.paypal.com@login-check.xyz/") .contains(.hiddenDestination))
        #expect(signs("Track it: usps-redelivery.com/track").contains(.borrowedName))
        #expect(signs("Pay at paypa1.com now").contains(.lookalikeName))
        #expect(signs("Visit amaz0n-support.net").contains(.lookalikeName))
        #expect(signs("netfllix.com/billing").contains(.lookalikeName))
        #expect(signs("Go to http://192.168.10.4/login").contains(.rawNumbers))
        #expect(signs("Open https://xn--pple-43d.com").contains(.disguisedLetters))
        #expect(signs("Open https://\u{0430}pple.com").contains(.disguisedLetters))
        #expect(signs("See bit.ly/3xYz").contains(.shortened))
        #expect(signs("a.b.c.d.example.com/x").contains(.manyParts))
        #expect(signs("Your E-ZPass toll: e-zpass-tolls.info/pay").contains(.borrowedName))
    }

    @Test func leavesOrganizationsOwnAddressesAlone() {
        for t in ["https://www.apple.com/iphone", "appleid.apple.com", "www.gov.uk/hmrc", "amazon.co.uk/orders",
                  "https://secure.chase.com", "paypal.me/maria", "irs.gov", "my.gov.au"] {
            #expect(i.links(in: t).flatMap(\.findings).isEmpty, "\(t)")
            #expect(!i.links(in: t).isEmpty, "\(t) should still be read as an address")
        }
    }

    @Test func ignoresThingsThatAreNotAddresses() {
        for t in ["Meeting at 3.30pm", "It was $1.99", "e.g. tomorrow", "U.S. mail", "photo.jpg", "Mr.Smith called",
                  "mail me at anna@example.com", "version 2.1.4", "Hi.How are you"] {
            #expect(i.links(in: t).isEmpty, "\(t): \(i.links(in: t))")
        }
    }

    @Test func doesNotMistakeSimilarOrdinaryNames() {
        for t in ["groups.io/g/garden", "applebees.com", "firstbank.com", "classic.com", "pineapple.org"] {
            #expect(i.links(in: t).flatMap(\.findings).isEmpty, "\(t): \(i.links(in: t))")
        }
    }

    @Test func practiceDomainsAreReadButNotFlagged() {
        let found = i.links(in: Story.message.text)
        #expect(found.map(\.destination) == ["wrenfield-fee.example"])
        #expect(found[0].findings.isEmpty)
    }

    @Test func boundedOnHostileInput() {
        let start = ContinuousClock.now
        _ = i.links(in: String(repeating: "a.", count: 100_000))
        _ = i.links(in: String(repeating: "x.com/ ", count: 20_000))
        _ = i.analyze(String(repeating: "a", count: 5_000) + ".com")
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(i.links(in: String(repeating: "site.com/a ", count: 50)).count <= LinkInspector.maximumLinks)
    }

    @Test func foldsAndMeasuresNames() {
        #expect(LinkInspector.fold("paypa1") == "paypal")
        #expect(LinkInspector.fold("rnicrosoft") == "microsoft")
        #expect(LinkInspector.distance("netflix", "netfllix") == 1)
        #expect(LinkInspector.distance("", "ab") == 2)
        #expect(LinkInspector.distance("abc", "abc") == 0)
    }
}

@Suite struct AssessmentTests {
    let c = MessageChecker()

    @Test func ordinaryMessagesFindNothing() {
        for t in ["Running late, see you at 6", "Dinner was $25, no rush", "Happy birthday Grandma!", ""] {
            #expect(c.assess(t).concern == .noSignsFound, "\(t): \(c.assess(t))")
        }
        // Any link is worth a look, but an organization's own address adds nothing more.
        let album = c.assess("Photos from Sunday: www.icloud.com/sharedalbum")
        #expect(album.concern == .worthChecking && album.linkFindings.isEmpty)
    }

    @Test func classicPatternsRiseToTheTop() {
        let story = c.assess(Story.message.text)
        #expect(story.concern == .strongSigns)
        let code = c.assess("This is your bank's fraud team. Reply with the 6-digit code to stop the payment, act now.")
        #expect(code.concern == .strongSigns)
        let secret = c.assess("This is your bank's fraud team. Reply with the 6-digit code, act now, and don't tell anyone.")
        #expect(secret.concern == .manyStrongSigns)
        let remote = c.assess("Microsoft support: your computer is infected. Install AnyDesk so we can fix it.")
        #expect(remote.cues.map(\.kind).contains(.remoteAccess))
        #expect(remote.concern >= .strongSigns)
        let toll = c.assess("Unpaid toll of $4.15. Pay at e-zpass-tolls.info/pay today to avoid a fine.")
        #expect(toll.concern == .manyStrongSigns)
        let threat = c.assess("A warrant has been issued for your arrest. Call now.")
        #expect(threat.cues.map(\.kind).contains(.threat))
    }

    @Test func everyPointIsExplained() {
        for t in ScenarioLibrary.messages.map(\.text) + ["Pay at paypa1.com", "Install TeamViewer now"] {
            let a = c.assess(t)
            let explained = a.cues.reduce(0) { $0 + MessageChecker.weight($1.kind) } + (a.links.map(\.weight).max() ?? 0)
            #expect(a.score == explained)
            #expect(a.concern == MessageChecker.concern(for: a.score))
        }
    }

    @Test func concernRisesMonotonically() {
        var last = Concern.noSignsFound
        for s in 0...12 {
            let level = MessageChecker.concern(for: s)
            #expect(level >= last)
            last = level
        }
        #expect(Concern.allCases.map(\.segments) == [0, 1, 2, 3])
    }

    @Test func wordingNeverGivesAVerdict() {
        let words = ["scam", "fraud", "safe", "danger", "fake", "genuine site", "legitimate"]
        let text = Concern.allCases.map { $0.title + " " + $0.advice } + LinkSign.allCases.map { $0.title + " " + $0.explanation }
        for t in text { for w in words { #expect(!t.lowercased().contains(w), "\(w) in \(t)") } }
        #expect(Concern.noSignsFound.advice.contains("does not prove"))
    }
}

@Suite struct RecoveryTests {
    @Test func everySituationEndsWithSomeoneToTell() {
        for m in Mishap.allCases {
            #expect(m.steps.count >= 3 && m.steps.count <= 6, "\(m)")
            #expect(m.steps.contains { $0.contactsTrustedPerson }, "\(m)")
            #expect(Set(m.steps.map(\.title)).count == m.steps.count, "\(m) repeats a step")
        }
    }

    @Test func neverPromisesRecovery() {
        for m in Mishap.allCases {
            for s in m.steps {
                let t = (s.title + " " + s.detail).lowercased()
                for w in ["guarantee", "will get your money back", "always recover", "100%"] { #expect(!t.contains(w), "\(m): \(t)") }
            }
        }
    }

    @Test func immediateDangerComesFirst() {
        #expect(Mishap.stillTalking.steps.first?.title.contains("Hang up") == true)
        #expect(Mishap.gaveRemoteAccess.steps.first?.title == "Disconnect")
    }

    @Test func trustedPeopleNeedAUsableNumber() throws {
        #expect(TrustedPerson(name: "Sam", phone: "+44 (0) 7700 900123").dialable == "+4407700900123")
        #expect(TrustedPerson(name: "Sam", phone: "555-0100").isComplete)
        #expect(!TrustedPerson(name: " ", phone: "555-0100").isComplete)
        #expect(TrustedPerson(name: "Sam", phone: "12").dialable == nil)
        #expect(TrustedPerson(name: "Sam", phone: "555;0100").dialable == nil, "no injected separators")
        #expect(TrustedPerson(name: "Sam", phone: "5+55").dialable == nil)
        let data = try JSONEncoder().encode(TrustedPerson(name: "Ana", phone: "123456"))
        #expect(try JSONDecoder().decode(TrustedPerson.self, from: data) == TrustedPerson(name: "Ana", phone: "123456"))
    }
}
