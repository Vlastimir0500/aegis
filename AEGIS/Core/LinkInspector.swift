import Foundation

/// Something about the way a web address is written that deserves a second look.
///
/// The inspector only reads text. It never opens, resolves, or follows an
/// address, so no website can learn that it was checked. A clean result means
/// "nothing unusual in how this address is written", never "this site is
/// genuine": a well-written address can still belong to anyone.
public enum LinkSign: String, Codable, CaseIterable, Sendable {
    case hiddenDestination, borrowedName, lookalikeName, disguisedLetters, rawNumbers, shortened, manyParts

    public var title: String {
        switch self {
        case .hiddenDestination: "There’s an @ sign in the address"
        case .borrowedName: "The address includes a familiar name"
        case .lookalikeName: "The spelling looks close to a familiar name"
        case .disguisedLetters: "Some letters may be hard to compare"
        case .rawNumbers: "The address uses numbers"
        case .shortened: "This looks like a short link"
        case .manyParts: "The address has many parts"
        }
    }

    public var explanation: String {
        switch self {
        case .hiddenDestination: "A name before the @ sign can be misleading. Use an app or number you already know to check."
        case .borrowedName: "Seeing a familiar name in an address does not show who runs the site. Check with the organization directly."
        case .lookalikeName: "A swapped letter or number, like 1 for l or 0 for o, is easy to miss when you are in a hurry."
        case .disguisedLetters: "Many languages use these letters. Similar-looking letters can also make it hard to tell two addresses apart."
        case .rawNumbers: "Numbers alone do not show who runs a site. Look for the organization’s own app instead."
        case .shortened: "Short links are common. The text alone does not show the final page. Check another way."
        case .manyParts: "Long chains of words and dots can push the part that matters out of sight."
        }
    }

    /// Design weights for prompting a check. No weight verifies a destination.
    public var weight: Int {
        switch self {
        case .hiddenDestination, .borrowedName, .lookalikeName, .disguisedLetters, .rawNumbers: 3
        case .shortened, .manyParts: 1
        }
    }
}

public struct LinkFinding: Equatable, Sendable {
    public var sign: LinkSign
    /// Specific to this address, for example which name was borrowed.
    public var detail: String
}

/// One address found in the text, split for visual comparison.
public struct LinkAnalysis: Equatable, Identifiable, Sendable {
    /// The address as it appears in the message.
    public var original: String
    /// Everything left of the deciding part, for example "paypal.com." in
    /// "paypal.com.account-help.top". Often empty.
    public var prefix: String
    /// An estimated domain from the visible text, for example "account-help.top".
    public var destination: String
    public var findings: [LinkFinding]
    public var id: String { original }

    public var weight: Int { findings.map(\.sign.weight).max() ?? 0 }
}

public struct LinkInspector: Sendable {
    /// Organizations whose names are commonly borrowed. Domains listed here are
    /// the organizations' own. This list is a starting point, not a guarantee:
    /// an unlisted name is simply not checked for borrowing.
    struct Organization: Sendable {
        let name: String
        let tokens: [String]
        let domains: [String]
    }

    static let organizations: [Organization] = [
        .init(name: "Apple", tokens: ["apple", "icloud", "itunes"], domains: ["apple.com", "icloud.com", "apple.co"]),
        .init(name: "Amazon", tokens: ["amazon", "amzn"], domains: ["amazon.com", "amazon.co.uk", "amazon.ca", "amazon.com.au", "amazon.de", "amazon.fr", "amazon.in", "amazon.co.jp", "amzn.to", "amzn.eu"]),
        .init(name: "PayPal", tokens: ["paypal"], domains: ["paypal.com", "paypal.me"]),
        .init(name: "USPS", tokens: ["usps"], domains: ["usps.com"]),
        .init(name: "UPS", tokens: ["ups"], domains: ["ups.com"]),
        .init(name: "FedEx", tokens: ["fedex"], domains: ["fedex.com"]),
        .init(name: "DHL", tokens: ["dhl"], domains: ["dhl.com", "dhl.de", "dhl.co.uk"]),
        .init(name: "Royal Mail", tokens: ["royalmail"], domains: ["royalmail.com", "royalmail.co.uk"]),
        .init(name: "Evri", tokens: ["evri"], domains: ["evri.com"]),
        .init(name: "Australia Post", tokens: ["auspost"], domains: ["auspost.com.au"]),
        .init(name: "Canada Post", tokens: ["canadapost"], domains: ["canadapost.ca", "canadapost-postescanada.ca"]),
        .init(name: "Netflix", tokens: ["netflix"], domains: ["netflix.com"]),
        .init(name: "Microsoft", tokens: ["microsoft", "outlook", "office365"], domains: ["microsoft.com", "live.com", "outlook.com", "office.com", "microsoftonline.com"]),
        .init(name: "Google", tokens: ["google", "gmail"], domains: ["google.com", "gmail.com", "youtube.com", "google.co.uk"]),
        .init(name: "Facebook", tokens: ["facebook"], domains: ["facebook.com", "fb.com", "meta.com"]),
        .init(name: "WhatsApp", tokens: ["whatsapp"], domains: ["whatsapp.com", "wa.me"]),
        .init(name: "Instagram", tokens: ["instagram"], domains: ["instagram.com"]),
        .init(name: "Bank of America", tokens: ["bankofamerica", "bofa"], domains: ["bankofamerica.com", "bofa.com"]),
        .init(name: "Chase", tokens: ["chase"], domains: ["chase.com"]),
        .init(name: "Wells Fargo", tokens: ["wellsfargo"], domains: ["wellsfargo.com"]),
        .init(name: "Citi", tokens: ["citibank"], domains: ["citi.com", "citibank.com"]),
        .init(name: "Barclays", tokens: ["barclays"], domains: ["barclays.co.uk", "barclays.com"]),
        .init(name: "HSBC", tokens: ["hsbc"], domains: ["hsbc.com", "hsbc.co.uk"]),
        .init(name: "Lloyds", tokens: ["lloyds", "lloydsbank"], domains: ["lloydsbank.com", "lloydsbank.co.uk"]),
        .init(name: "Commonwealth Bank", tokens: ["commbank"], domains: ["commbank.com.au"]),
        .init(name: "the IRS", tokens: ["irs"], domains: ["irs.gov"]),
        .init(name: "HMRC", tokens: ["hmrc"], domains: ["gov.uk"]),
        .init(name: "Medicare", tokens: ["medicare"], domains: ["medicare.gov", "medicare.gov.au"]),
        .init(name: "Social Security", tokens: ["socialsecurity", "ssa"], domains: ["ssa.gov"]),
        .init(name: "myGov", tokens: ["mygov"], domains: ["my.gov.au", "gov.au"]),
        .init(name: "E-ZPass", tokens: ["ezpass"], domains: ["e-zpassny.com", "ezpassnj.com", "e-zpassiag.com", "ezpassva.com", "ezpassmd.com"]),
        .init(name: "Walmart", tokens: ["walmart"], domains: ["walmart.com"]),
        .init(name: "Costco", tokens: ["costco"], domains: ["costco.com"]),
        .init(name: "eBay", tokens: ["ebay"], domains: ["ebay.com", "ebay.co.uk"]),
        .init(name: "Coinbase", tokens: ["coinbase"], domains: ["coinbase.com"]),
        .init(name: "Venmo", tokens: ["venmo"], domains: ["venmo.com"]),
        .init(name: "Zelle", tokens: ["zelle"], domains: ["zellepay.com", "zelle.com"]),
    ]

    static let shorteners: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "ow.ly", "is.gd", "buff.ly", "rebrand.ly", "cutt.ly", "shorturl.at",
        "tiny.cc", "rb.gy", "t.ly", "s.id", "lnkd.in", "bit.do", "v.gd", "tinu.be", "short.gy",
    ]

    /// Two-part endings under which organizations register names. Without the
    /// public suffix list this is an approximation that covers common cases.
    static let twoPartEndings: Set<String> = [
        "co.uk", "org.uk", "gov.uk", "ac.uk", "nhs.uk", "com.au", "net.au", "org.au", "gov.au", "edu.au", "co.nz", "org.nz",
        "govt.nz", "co.jp", "co.in", "gov.in", "co.za", "com.br", "com.mx", "com.sg", "gov.sg", "com.hk", "co.kr", "com.cn",
        "com.tr", "com.ar", "co.il", "com.my", "com.ph", "gc.ca",
    ]

    /// Endings that make a bare word.word count as an address. Anything with a
    /// scheme, "www." or a path counts regardless of its ending.
    static let commonEndings: Set<String> = [
        "com", "net", "org", "info", "biz", "co", "io", "me", "us", "uk", "ca", "au", "nz", "de", "fr", "es", "it", "nl", "in",
        "ly", "gov", "edu", "app", "link", "click", "xyz", "top", "shop", "site", "online", "live", "vip", "icu", "cfd", "sbs",
        "store", "help", "support", "today", "life", "world", "cc", "tk", "ml", "ga", "cf", "gq", "work", "buzz", "rest",
        "mobi", "page", "id", "ai", "tv", "ws", "su", "ru", "cn", "example",
    ]

    static let notAddresses: Set<String> = [
        "txt", "pdf", "jpg", "jpeg", "png", "gif", "heic", "doc", "docx", "xls", "xlsx", "csv", "mp3", "mp4", "mov", "m4a",
    ]

    private let candidate: NSRegularExpression

    public init() {
        // A run of address characters containing at least one dot or a scheme.
        candidate = try! NSRegularExpression(
            pattern: #"(?:[a-z][a-z0-9+.-]*://)?[^\s<>"'()\[\]{}]*[^\s<>"'()\[\]{}.,!?;:]"#,
            options: .caseInsensitive)
    }

    /// Maximum number of distinct addresses examined per message.
    public static let maximumLinks = 8

    public func links(in raw: String) -> [LinkAnalysis] {
        links(inNormalizedText: CueDetector.normalized(raw))
    }

    func links(inNormalizedText text: String) -> [LinkAnalysis] {
        let range = NSRange(text.startIndex..., in: text)
        // A long paste may repeat one address hundreds of times. Avoid
        // repeating tokenization and brand comparisons. Keep the second
        // set for case and punctuation variants of *accepted* addresses.
        var candidates = Set<Substring>()
        var seen = Set<String>()
        var out: [LinkAnalysis] = []
        for m in candidate.matches(in: text, range: range) {
            guard out.count < Self.maximumLinks, let r = Range(m.range, in: text) else { break }
            let word = text[r]
            guard word.contains("."), candidates.insert(word).inserted,
                  let analysis = analyze(String(word)),
                  seen.insert(analysis.original.lowercased()).inserted else { continue }
            out.append(analysis)
        }
        return out
    }

    /// Reads one candidate. Returns nil when the text is not an address.
    public func analyze(_ word: String) -> LinkAnalysis? {
        guard word.prefix(2_001).count <= 2_000, word.contains(".") else { return nil }
        var rest = Substring(word)
        var hasScheme = false
        if let scheme = rest.range(of: "://") {
            let name = rest[..<scheme.lowerBound].lowercased()
            guard ["http", "https"].contains(name) else { return nil }
            rest = rest[scheme.upperBound...]
            hasScheme = true
        }
        // The authority ends at the first path, query, or fragment character.
        let end = rest.firstIndex { "/?#\\".contains($0) } ?? rest.endIndex
        let authority = rest[..<end]
        let hasPath = end != rest.endIndex
        var findings: [LinkFinding] = []
        var hostPart = authority
        if let at = authority.lastIndex(of: "@") {
            // An email address is not a link unless it carries a scheme or path.
            guard hasScheme || hasPath else { return nil }
            hostPart = authority[authority.index(after: at)...]
            findings.append(.init(sign: .hiddenDestination, detail: "The text after the @ sign reads \(hostPart.lowercased())."))
        }
        if let colon = hostPart.lastIndex(of: ":"), hostPart[hostPart.index(after: colon)...].allSatisfy(\.isNumber) {
            hostPart = hostPart[..<colon]
        }
        let host = hostPart.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty && $0.count <= 63 }) else { return nil }
        let ending = labels.last!
        let isNumbers = labels.count == 4 && labels.allSatisfy { $0.count <= 3 && $0.allSatisfy(\.isNumber) }
        if !isNumbers {
            guard ending.allSatisfy(\.isLetter) || ending.hasPrefix("xn--"), ending.count >= 2,
                  !Self.notAddresses.contains(ending) else { return nil }
            let explicit = hasScheme || host.hasPrefix("www.") || hasPath
            guard explicit || Self.commonEndings.contains(ending) || ending.unicodeScalars.contains(where: { !$0.isASCII }) else { return nil }
            // "e.g." and initials have one-letter parts.
            guard explicit || labels.dropLast().contains(where: { $0.count >= 2 }) else { return nil }
        }

        let destination = isNumbers ? host : Self.registrable(labels)
        let prefix = host.count > destination.count ? String(host.dropLast(destination.count)) : ""
        let original = word.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))

        if isNumbers {
            findings.append(.init(sign: .rawNumbers, detail: "The address includes \(host)."))
        }
        if host.contains("xn--") || host.unicodeScalars.contains(where: { !$0.isASCII }) {
            findings.append(.init(sign: .disguisedLetters, detail: "The name includes international characters or their encoded form."))
        }
        if Self.shorteners.contains(host) {
            findings.append(.init(sign: .shortened, detail: "\(host) is commonly used to shorten addresses."))
        }
        if labels.count >= 5 {
            findings.append(.init(sign: .manyParts, detail: "It has \(labels.count) parts separated by dots."))
        }
        if !isNumbers, let name = borrowed(host: host, labels: labels) {
            findings.append(.init(sign: .borrowedName, detail: "The text mentions \(name). AEGIS does not recognize \(destination) as one of its addresses."))
        } else if !isNumbers, let name = lookalike(destination) {
            findings.append(.init(sign: .lookalikeName, detail: "Compare the spelling of \(destination) with \(name)."))
        }
        return LinkAnalysis(original: original, prefix: prefix, destination: destination, findings: findings)
    }

    /// The name an organization registers, with its ending.
    static func registrable(_ labels: [String]) -> String {
        let n = labels.count
        if n >= 3, twoPartEndings.contains(labels[(n - 2)...].joined(separator: ".")) {
            return labels[(n - 3)...].joined(separator: ".")
        }
        return labels[(n - 2)...].joined(separator: ".")
    }

    private static func isOwn(_ host: String, _ org: Organization) -> Bool {
        org.domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func words(in label: String) -> [String] {
        label.split(separator: "-").map(String.init)
    }

    private func borrowed(host: String, labels: [String]) -> String? {
        let parts = labels.dropLast().map { label in
            (Self.words(in: label), label.replacingOccurrences(of: "-", with: ""))
        }
        for org in Self.organizations where !Self.isOwn(host, org) {
            for (words, joined) in parts {
                let found = words.contains { org.tokens.contains($0) }
                    || org.tokens.contains { $0.count >= 6 && joined.hasPrefix($0) }
                if found { return org.name }
            }
        }
        return nil
    }

    private func lookalike(_ destination: String) -> String? {
        let labels = destination.split(separator: ".").map(String.init)
        guard let name = labels.first else { return nil }
        let components = Self.words(in: name).map { ($0, Self.fold($0)) }
        for org in Self.organizations where !Self.isOwn(destination, org) {
            for (word, folded) in components {
                for token in org.tokens where token.count >= 4 && word != token {
                    if folded == token || (token.count >= 6 && Self.distance(word, token) == 1) { return org.name }
                }
            }
        }
        return nil
    }

    /// Undo the substitutions used to imitate names: digits for letters, "rn" for "m", "vv" for "w".
    static func fold(_ s: String) -> String {
        let map: [Character: Character] = ["0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "@": "a"]
        let swapped = String(s.map { map[$0] ?? $0 })
        return swapped.replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
    }

    /// Edit distance, bounded to short names.
    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        guard abs(x.count - y.count) <= 2, x.count < 64, y.count < 64 else { return 99 }
        var row = Array(0...y.count)
        for i in 1...max(x.count, 1) where !x.isEmpty {
            var previous = row[0]
            row[0] = i
            for j in 1...max(y.count, 1) where !y.isEmpty {
                let saved = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, previous + (x[i - 1] == y[j - 1] ? 0 : 1))
                previous = saved
            }
        }
        return row[y.count]
    }
}
