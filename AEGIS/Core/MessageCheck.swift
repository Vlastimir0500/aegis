import Foundation

/// How much a message deserves checking before acting on it.
///
/// This is a count of warning signs, not a verdict. The lowest level means no
/// familiar signs were found, which the interface must never present as a
/// clean bill of health. Nothing here can tell who really sent a message.
public enum Concern: Int, Comparable, CaseIterable, Codable, Sendable {
    case noSignsFound, worthChecking, strongSigns, manyStrongSigns

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self {
        case .noSignsFound: "No familiar warning signs"
        case .worthChecking: "Worth a second look"
        case .strongSigns: "Strong warning signs"
        case .manyStrongSigns: "Stop and check first"
        }
    }

    public var advice: String {
        switch self {
        case .noSignsFound:
            "That does not prove who sent it. If it asks you to do anything, check for yourself first."
        case .worthChecking:
            "Before you act, contact the organization or person directly, with a number or app you already know."
        case .strongSigns:
            "Don’t reply, tap links, pay or share codes. Check another way first."
        case .manyStrongSigns:
            "Several strong signs appear together. Don’t reply, tap links, pay or share codes. If you already did, AEGIS can help you with what to do next."
        }
    }

    /// Filled segments on a four-segment meter.
    public var segments: Int { rawValue }
}

/// Everything AEGIS can say about one message, from the text alone.
public struct MessageAssessment: Equatable, Sendable {
    /// The text as examined, with disguises removed. Quotes refer to it.
    public var text: String
    public var cues: [Cue]
    public var links: [LinkAnalysis]
    public var score: Int
    public var concern: Concern

    /// Link findings worth showing, strongest first, one per address.
    public var linkFindings: [(link: LinkAnalysis, finding: LinkFinding)] {
        links.compactMap { link in link.findings.max { $0.sign.weight < $1.sign.weight }.map { (link, $0) } }
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.text == b.text && a.cues == b.cues && a.links == b.links && a.score == b.score && a.concern == b.concern
    }
}

/// Combines wording cues and address signs into one transparent assessment.
///
/// Every point of the score comes from a cue or address sign that is shown to
/// the person with the words that caused it. There is no hidden model.
public struct MessageChecker: Sendable {
    private let cues = CueDetector()
    private let inspector = LinkInspector()

    public init() {}

    public static func weight(_ kind: CueKind) -> Int {
        switch kind {
        case .urgency, .impersonation, .link, .callback, .prize: 1
        case .payment, .secrecy, .threat: 2
        case .credentials, .remoteAccess: 3
        }
    }

    /// Score thresholds for each level. One weak sign is common in ordinary
    /// messages; strong signs are ones a known organization would not send.
    public static func concern(for score: Int) -> Concern {
        switch score {
        case ..<1: .noSignsFound
        case 1...2: .worthChecking
        case 3...5: .strongSigns
        default: .manyStrongSigns
        }
    }

    public func assess(_ raw: String) -> MessageAssessment {
        let text = CueDetector.normalized(raw)
        let found = cues.cues(in: raw)
        let links = inspector.links(in: raw)
        let linkScore = links.map(\.weight).max() ?? 0
        let score = found.reduce(0) { $0 + Self.weight($1.kind) } + linkScore
        return MessageAssessment(text: text, cues: found, links: links, score: score, concern: Self.concern(for: score))
    }
}
