import Foundation

/// How much a message deserves checking before acting on it.
///
/// The level summarizes weighted clues. The lowest level means no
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
            "That does not prove who sent it. AEGIS can miss things. Before acting, check with a person or organization using a number you already trust."
        case .worthChecking:
            "Before you act, contact the organization or person directly, with a number or app you already know."
        case .strongSigns:
            "Don’t reply, tap links, pay or share codes. Check another way first."
        case .manyStrongSigns:
            "Several signs appear together. Don’t reply, tap links, pay or share codes. If you already did, see what to do next."
        }
    }

    /// Filled segments on a three-segment meter.
    public var segments: Int { rawValue }
}

/// Everything AEGIS can say about one message, from the text alone.
public struct MessageAssessment: Equatable, Sendable {
    /// The normalized text actually examined. Quotes refer to this text.
    public var text: String
    public var wasTruncated: Bool
    public var cues: [Cue]
    public var links: [LinkAnalysis]
    public var score: Int
    public var concern: Concern

    /// Link findings worth showing, strongest first, one per address.
    public var linkFindings: [(link: LinkAnalysis, finding: LinkFinding)] {
        links.compactMap { link in link.findings.max { $0.sign.weight < $1.sign.weight }.map { (link, $0) } }
            .sorted { $0.1.sign.weight > $1.1.sign.weight }
    }

    /// The same scope limitation belongs in visible and spoken results.
    public var coverageNote: String? {
        var notes: [String] = []
        if wasTruncated { notes.append("Only the first part of the message was checked. Check the remaining text separately.") }
        if links.count == LinkInspector.maximumLinks {
            notes.append("AEGIS checked up to \(LinkInspector.maximumLinks) different web addresses. Check any others separately.")
        }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }

    /// Share the reasons without speaking pasted account details or addresses.
    public var spokenSummary: String {
        var sentences = [coverageNote, concern.title + ".", concern.advice].compactMap { $0 }
        var mentioned = Set<LinkSign>()
        sentences += cues.map { $0.kind.title + "." }
        for item in linkFindings where mentioned.insert(item.finding.sign).inserted {
            sentences.append(item.finding.sign.title + ".")
        }
        return sentences.joined(separator: " ")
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

    /// Design thresholds for how strongly to suggest checking. Ordinary
    /// messages can include any of these signs, even several together.
    public static func concern(for score: Int) -> Concern {
        switch score {
        case ..<1: .noSignsFound
        case 1...2: .worthChecking
        case 3...5: .strongSigns
        default: .manyStrongSigns
        }
    }

    public func assess(_ raw: String) -> MessageAssessment {
        let input = CueDetector.prepared(raw)
        let found = cues.cues(inNormalizedText: input.text)
        let links = inspector.links(inNormalizedText: input.text)
        let linkScore = links.map(\.weight).max() ?? 0
        let score = found.reduce(0) { $0 + Self.weight($1.kind) } + linkScore
        return MessageAssessment(text: input.text, wasTruncated: input.wasTruncated, cues: found,
                                 links: links, score: score, concern: Self.concern(for: score))
    }
}
