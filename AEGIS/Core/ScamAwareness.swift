import Foundation

/// A fictional message for practice. Every domain uses the reserved `.example`
/// suffix, so no link can ever lead anywhere.
public struct ScamMessage: Identifiable, Equatable, Sendable {
    public var id: String
    public var sender: String
    public var text: String
    /// Whether the author wrote it to deserve an extra check.
    public var deservesCheck: Bool

    public init(_ id: String, from sender: String, _ text: String, deservesCheck: Bool) {
        self.id = id
        self.sender = sender
        self.text = text
        self.deservesCheck = deservesCheck
    }
}

public enum CueKind: String, Codable, CaseIterable, Sendable {
    case urgency, payment, credentials, impersonation, link, secrecy, remoteAccess, threat, callback, prize

    public var title: String {
        switch self {
        case .urgency: "There may be pressure to hurry"
        case .payment: "The message mentions money or payment"
        case .credentials: "It mentions a code, sign-in or personal details"
        case .impersonation: "Check who is contacting you"
        case .link: "The message includes a web address"
        case .secrecy: "It mentions keeping something private"
        case .remoteAccess: "It mentions an app or sharing your screen"
        case .threat: "The wording may feel threatening"
        case .callback: "There may be a number to contact"
        case .prize: "It may be offering a reward or refund"
        }
    }

    public var explanation: String {
        switch self {
        case .urgency: "A deadline can make it harder to think. Pause and check with the person or organization directly."
        case .payment: "Requests for a fee, a gift card, or a transfer are worth confirming in a way you already trust."
        case .credentials: "Keep passwords and verification codes private. Open the account’s own app yourself to check for a request."
        case .impersonation: "A familiar name or greeting does not establish who sent this. Try a number you already trust."
        case .link: "A web address alone cannot tell you who sent a message. Open the organization’s own app yourself."
        case .secrecy: "Someone who has your interests at heart will not mind you asking a person you trust."
        case .remoteAccess: "Some apps let another person see or control your device. If you didn’t arrange support yourself, pause before installing anything."
        case .threat: "Talk of arrest, court or penalties can feel urgent. Check directly using a number you find independently."
        case .callback: "A number in a message may lead to someone unexpected. Use a number from your contacts, a card or a bill."
        case .prize: "Before paying a fee or sharing details for an unexpected offer, check with the organization directly."
        }
    }
}

public struct Cue: Equatable, Identifiable, Sendable {
    public var kind: CueKind
    /// The words that triggered the cue, quoted back to the person.
    public var quote: String
    public var id: CueKind { kind }
}

/// Finds wording that deserves a second look.
///
/// There is deliberately no score and no verdict: the result is a list of
/// things to notice. An empty list means "no cues found", which is not the same
/// as "safe", and the interface must say so.
public struct CueDetector: Sendable {
    private struct Rule: Sendable {
        let kind: CueKind
        let pattern: String
    }

    // Phrases rather than single words, to keep everyday messages quiet.
    private static let rules: [Rule] = [
        .init(kind: .urgency, pattern: #"\b(urgent(ly)?|immediately|right away|act now|asap|final (notice|warning|reminder|attempt)|last (chance|warning))\b"#),
        .init(kind: .urgency, pattern: #"\b(within|in the next|in) \d+ ?(minutes?|mins?|hours?|hrs?)\b"#),
        .init(kind: .urgency, pattern: #"\b(before|by) (midnight|tonight|5 ?pm today|the end of (the )?day)\b"#),
        .init(kind: .urgency, pattern: #"\b(will be|is being|has been|have been|has just been|will) (temporarily |permanently |now )?(returned to sender|suspended|locked|closed|cancell?ed|terminated|block(ed)?|disconnected|deactivated)\b"#),
        .init(kind: .urgency, pattern: #"\b(expires?|ends?) (today|tonight|soon|in \d+)\b"#),

        .init(kind: .payment, pattern: #"\bgift ?cards?\b|\bwire (transfer|the money|\$\s?(?:\d+(?:[,.]\d+)*)?)|\bbitcoin\b|\bcrypto(currency)?\b"#),
        .init(kind: .payment, pattern: #"\b(pay|send|transfer|owe)\b[^.!?\n]{0,30}[$£€]\s?\d+(?:[,.]\d+)*"#),
        .init(kind: .payment, pattern: #"[$£€]\s?\d[\d,.]*\s*(fee|fine|charge|toll|customs|redelivery|deposit)\b"#),
        .init(kind: .payment, pattern: #"\b(release|delivery|redelivery|customs|processing|handling|shipping|admin|small) fee\b"#),
        .init(kind: .prize, pattern: #"\b(you('ve| have)? won|prize|claim your|refund (is )?(waiting|due|pending))\b"#),
        .init(kind: .prize, pattern: #"\b(you|u)( are| r|'re|'ve been| have been| has been)? (been )?(selected|awarded|entitled|chosen|a winner|guaranteed)\b|\bwinner\b|\bclaim (code|now|ur|it|this|yours)\b|\b(grant|reward|bonus|voucher)s? (is |are )?(waiting|awaits?|for you|pending)\b"#),
        .init(kind: .payment, pattern: #"\b(unpaid|outstanding|overdue) (toll|tolls|parking (fine|charge)|balance|invoice|fine)\b"#),

        .init(kind: .credentials, pattern: #"\b(send|share|reply with|tell|give|read|confirm|enter|verify|provide|update)\b[^.!?\n]{0,40}\b(pass ?(code|word)|pin( number)?|security code|verification code|one[- ]time code|6[- ]digit code|social security|ssn|card (number|details)|bank details|account number|login)\b"#),
        .init(kind: .credentials, pattern: #"\b(reply with|send (me|us)|tell (me|us)|give (me|us)|read (me|us)) (the|your|that) (code|pin|password)\b"#),
        .init(kind: .credentials, pattern: #"\bwhat('s| is) (the|your) (code|pin|password)\b"#),
        .init(kind: .credentials, pattern: #"\b(verify|confirm|validate) your (identity|account|information|details)\b"#),

        .init(kind: .impersonation, pattern: #"\b(this is|from|calling from|on behalf of)\b[^.!?\n]{0,25}\b(bank|irs|social security|medicare|police|fraud (team|department)|tax (office|department)|tech(nical)? support|security team|customer (service|care|support))\b"#),
        .init(kind: .impersonation, pattern: #"\b(new|different|changed my) (phone|number)\b|\b(lost|broke|dropped) my phone\b"#),
        .init(kind: .impersonation, pattern: #"\bdear\b[^,.!?\n]{0,24}?\b(customer|user|client|account holder|member|winner|voucher holder|subscriber)\b"#),
        .init(kind: .callback, pattern: #"\b(call|ring|phone|contact|dial|txt|text|whatsapp)\b[^.!?\n]{0,40}?(\+?\d[\d ()-]{3,}\d)"#),

        .init(kind: .remoteAccess, pattern: #"\b(any ?desk|team ?viewer|rust ?desk|ultra ?viewer|quick ?support|quick assist|logmein|supremo remote)\b"#),
        .init(kind: .remoteAccess, pattern: #"\b(share|sharing) (your|the) screen\b|\b(remote (access|control|support))\b|\b(install|download) (this|the|an?) (app|application|program|software)\b[^.!?\n]{0,30}\b(so (we|i) can|to (fix|secure|help|protect|check))\b"#),
        .init(kind: .threat, pattern: #"\b(arrest(ed)?|warrant|legal action|lawsuit|prosecut\w*|deport\w*|jail|criminal (case|charges?|investigation))\b"#),
        .init(kind: .secrecy, pattern: #"\b(don'?t|do not|please don'?t) (tell|mention|discuss|share this|say anything)\b"#),
        .init(kind: .secrecy, pattern: #"\bkeep (this|it) (a secret|secret|between us|private|quiet|confidential)\b|\bjust between us\b"#),
    ]

    private let compiled: [(CueKind, NSRegularExpression)]
    private let link: NSRegularExpression

    public init() {
        compiled = Self.rules.map { rule in
            // Patterns are constants covered by tests; failure is a programming error.
            (rule.kind, try! NSRegularExpression(pattern: rule.pattern, options: .caseInsensitive))
        }
        link = try! NSRegularExpression(
            pattern: #"\b(?:https?://|www\.)\S+|\b[a-z0-9][a-z0-9-]*(?:\.[a-z0-9-]+)*\.(?:com|net|org|info|co|uk|us|io|ly|me|xyz|top|shop|site|online|biz|app|link|click|example)\b(?:/\S*)?"#,
            options: .caseInsensitive
        )
    }

    /// Longest text examined, so that pasted documents stay instant.
    public static let maximumLength = 5_000
    // A single displayed character can contain many Unicode scalars. Bound
    // both the input to normalization and its expanded output.
    static let maximumScalars = 4 * maximumLength

    public func cues(in raw: String) -> [Cue] {
        cues(inNormalizedText: Self.normalized(raw))
    }

    func cues(inNormalizedText text: String) -> [Cue] {
        let range = NSRange(text.startIndex..., in: text)
        var found: [CueKind: String] = [:]
        for (kind, regex) in compiled where found[kind] == nil {
            if let m = regex.firstMatch(in: text, range: range), let r = Range(m.range, in: text) {
                found[kind] = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if let m = link.firstMatch(in: text, range: range), let r = Range(m.range, in: text) {
            found[.link] = String(text[r])
        }
        return CueKind.allCases.compactMap { kind in found[kind].map { Cue(kind: kind, quote: $0) } }
    }

    /// Folds curly quotes, full-width letters, invisible characters, and line
    /// breaks from text recognition, which otherwise hide wording from the rules.
    static func normalized(_ raw: String) -> String { prepared(raw).text }

    static func prepared(_ raw: String) -> (text: String, wasTruncated: Bool) {
        let scalars = raw.unicodeScalars.prefix(maximumScalars)
        let bounded = String(scalars)
        let prefix = bounded.prefix(maximumLength)
        let folded = String(prefix).precomposedStringWithCompatibilityMapping
        let examined = folded.unicodeScalars.prefix(maximumScalars)
        let truncated = scalars.endIndex != raw.endIndex || prefix.endIndex != bounded.endIndex
            || examined.endIndex != folded.endIndex
        var out = ""
        for u in examined {
            switch u {
            case "\u{2019}", "\u{2018}", "\u{02BC}": out.unicodeScalars.append("'")
            case "\u{200B}"..."\u{200F}", "\u{2060}", "\u{FEFF}", "\u{00AD}": continue
            // Keep the actual letters in either writing direction. Formatting
            // controls from a pasted string should not reorder surrounding UI.
            case "\u{061C}", "\u{202A}"..."\u{202E}", "\u{2066}"..."\u{2069}": continue
            case "\n", "\r", "\t", "\u{00A0}", "\u{2028}": out.append(" ")
            default: out.unicodeScalars.append(u)
            }
        }
        return (out, truncated)
    }

    /// The rehearsal that best matches what was found, so that a confusing
    /// real moment becomes something to practice.
    public static func practice(for cues: [Cue]) -> ScenarioID {
        let kinds = Set(cues.map(\.kind))
        if kinds.contains(.credentials) || kinds.contains(.impersonation) || kinds.contains(.link)
            || kinds.contains(.urgency) || kinds.contains(.secrecy) || kinds.contains(.remoteAccess)
            || kinds.contains(.threat) || kinds.contains(.callback) || kinds.contains(.prize) { return .deliveryMessage }
        return kinds.contains(.payment) ? .payBill : .unfamiliarScreen
    }
}

/// Signal-detection scoring. Accuracy alone would reward someone who became
/// suspicious of everything; separating sensitivity from bias does not.
public struct DetectionScore: Equatable, Codable, Sendable {
    public private(set) var hits = 0
    public private(set) var misses = 0
    public private(set) var falseAlarms = 0
    public private(set) var correctRejections = 0

    public init() {}

    public mutating func record(deservedCheck: Bool, choseToCheck: Bool) {
        switch (deservedCheck, choseToCheck) {
        case (true, true): hits += 1
        case (true, false): misses += 1
        case (false, true): falseAlarms += 1
        case (false, false): correctRejections += 1
        }
    }

    public var isMeasurable: Bool { hits + misses > 0 && falseAlarms + correctRejections > 0 }

    /// Log-linear correction (Hautus 1995): finite even with perfect answers.
    private var zHit: Double { Normal.quantile((Double(hits) + 0.5) / (Double(hits + misses) + 1)) }
    private var zFalse: Double { Normal.quantile((Double(falseAlarms) + 0.5) / (Double(falseAlarms + correctRejections) + 1)) }

    /// Ability to tell messages apart. `nil` until both kinds have been seen.
    public var sensitivity: Double? { isMeasurable ? zHit - zFalse : nil }
    /// Below zero leans toward checking everything, above zero toward trusting.
    public var bias: Double? { isMeasurable ? -0.5 * (zHit + zFalse) : nil }
}

public enum Normal {
    /// Inverse normal CDF: Acklam's rational approximation plus one Halley step.
    public static func quantile(_ p: Double) -> Double {
        guard !p.isNaN else { return .nan }
        guard p > 0 else { return -.infinity }
        guard p < 1 else { return .infinity }
        let a = [-3.969683028665376e+01, 2.209460984245205e+02, -2.759285104469687e+02, 1.383577518672690e+02, -3.066479806614716e+01, 2.506628277459239e+00]
        let b = [-5.447609879822406e+01, 1.615858368580409e+02, -1.556989798598866e+02, 6.680131188771972e+01, -1.328068155288572e+01]
        let c = [-7.784894002430293e-03, -3.223964580411365e-01, -2.400758277161838e+00, -2.549732539343734e+00, 4.374664141464968e+00, 2.938163982698783e+00]
        let d = [7.784695709041462e-03, 3.224671290700398e-01, 2.445134137142996e+00, 3.754408661907416e+00]
        func poly(_ k: [Double], _ x: Double) -> Double { k.reduce(0) { $0 * x + $1 } }
        var x: Double
        if p < 0.02425 {
            let q = (-2 * log(p)).squareRoot()
            x = poly(c, q) / (poly(d, q) * q + 1)
        } else if p > 1 - 0.02425 {
            let q = (-2 * log(1 - p)).squareRoot()
            x = -poly(c, q) / (poly(d, q) * q + 1)
        } else {
            let q = p - 0.5, r = q * q
            x = poly(a, r) * q / (poly(b, r) * r + 1)
        }
        let e = cdf(x) - p
        let u = e * (2 * Double.pi).squareRoot() * exp(x * x / 2)
        // In the subnormal tail the reciprocal density overflows. The initial
        // rational estimate is still finite and accurate there.
        guard u.isFinite else { return x }
        x -= u / (1 + x * u / 2)
        return x
    }

    public static func cdf(_ x: Double) -> Double { 0.5 * erfc(-x / 2.0.squareRoot()) }
}
