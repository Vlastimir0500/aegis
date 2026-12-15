import AEGISCore
import Foundation

// aegis-bench protection <UCI SMSSpamCollection> <Mishra-Soni Dataset_5971.csv> <output.json>
// Measures the message checker on two public, labelled SMS corpora. Neither is
// stored in this repository. Both are historical and in English.

struct LabelResult: Codable {
    var messages = 0
    var anyCue = 0
    var byConcern: [String: Int] = [:]
    var atLeastWorthChecking = 0
    var atLeastStrong = 0
    var withLink = 0
    var linkSigns: [String: Int] = [:]
    var cueKinds: [String: Int] = [:]
}

struct CorpusResult: Codable {
    var source: String
    var license: String
    var labels: [String: LabelResult]
}

struct ProtectionResult: Codable {
    var thresholds: [String: Int]
    var corpora: [CorpusResult]
    var splitAudit: SplitAudit
    var microsecondsPerMessage: Double
}

/// A row split can put identical texts on opposite sides. Count each
/// matching row once, even when the other corpus contains multiple copies.
struct SplitAudit: Codable {
    var heldOutMatchingTuning: [String: Int] = [:]
    var heldOutMatchingUCI: [String: Int] = [:]
    var allMatchingUCI: [String: Int] = [:]
    var heldOutWithoutTuningMatches: CorpusResult
}

/// RFC 4180 rows: quoted fields may contain commas, quotes and line breaks.
func csvRows(_ text: String) -> [[String]]? {
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
    var it = text.unicodeScalars.makeIterator()
    var pending: Unicode.Scalar? = nil
    func next() -> Unicode.Scalar? { if let p = pending { pending = nil; return p }; return it.next() }
    while let c = next() {
        if quoted {
            if c == "\"" {
                if let d = next() {
                    if d == "\"" { field.unicodeScalars.append(d) }
                    else {
                        guard d == "," || d == "\n" || d == "\r" else { return nil }
                        quoted = false
                        pending = d
                    }
                } else { quoted = false }
            } else { field.unicodeScalars.append(c) }
        } else if c == "\"" {
            guard field.isEmpty else { return nil }
            quoted = true
        }
        else if c == "," { row.append(field); field = "" }
        else if c == "\n" || c == "\r" {
            if c == "\r", let d = next(), d != "\n" { pending = d }
            row.append(field); field = ""
            rows.append(row)
            row = []
        } else { field.unicodeScalars.append(c) }
    }
    guard !quoted else { return nil }
    if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
    return rows
}

func evaluate(_ items: [(label: String, text: String)], source: String, license: String) -> CorpusResult {
    let checker = MessageChecker()
    var labels: [String: LabelResult] = [:]
    for (label, text) in items {
        let a = checker.assess(text)
        var r = labels[label, default: LabelResult()]
        r.messages += 1
        if !a.cues.isEmpty { r.anyCue += 1 }
        r.byConcern["\(a.concern)", default: 0] += 1
        if a.concern >= .worthChecking { r.atLeastWorthChecking += 1 }
        if a.concern >= .strongSigns { r.atLeastStrong += 1 }
        if !a.links.isEmpty { r.withLink += 1 }
        for s in Set(a.links.flatMap { $0.findings.map(\.sign.rawValue) }) { r.linkSigns[s, default: 0] += 1 }
        for c in a.cues { r.cueKinds[c.kind.rawValue, default: 0] += 1 }
        labels[label] = r
    }
    return CorpusResult(source: source, license: license, labels: labels)
}

private typealias LabeledMessage = (label: String, text: String)

/// Never discard a malformed row. A single dropped row would swap every
/// later tuning and held-out assignment.
private func readItems(_ uci: String, _ mishra: String) -> (uci: [LabeledMessage], sms: [LabeledMessage])? {
    var a: [LabeledMessage] = [], b: [LabeledMessage] = []
    for line in uci.split(whereSeparator: \.isNewline) {
        let p = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        guard p.count == 2, p[0] == "ham" || p[0] == "spam",
              !p[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        a.append((String(p[0]), String(p[1])))
    }
    guard let rows = csvRows(mishra), let header = rows.first, Set(header).count == header.count,
          let li = header.firstIndex(of: "LABEL"), let ti = header.firstIndex(of: "TEXT") else { return nil }
    for row in rows.dropFirst() {
        guard row.count == header.count else { return nil }
        let label = row[li].lowercased().trimmingCharacters(in: .whitespaces)
        guard ["ham", "spam", "smishing"].contains(label),
              !row[ti].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        b.append((label, row[ti]))
    }
    guard !a.isEmpty, !b.isEmpty else { return nil }
    return (a, b)
}

private func auditSplit(_ uci: [LabeledMessage], _ sms: [LabeledMessage]) -> SplitAudit {
    // Compare the original UTF-8 payloads, without normalizing case, accents
    // or whitespace. Keep only aggregate counts in the report.
    let uciTexts = Set(uci.map { Data($0.text.utf8) })
    let tuning = Set(sms.enumerated().filter { $0.offset.isMultiple(of: 2) }.map { Data($0.element.text.utf8) })
    var heldTuning: [String: Int] = [:], heldUCI: [String: Int] = [:], allUCI: [String: Int] = [:]
    var remaining: [LabeledMessage] = []
    for (index, item) in sms.enumerated() {
        let bytes = Data(item.text.utf8)
        let inUCI = uciTexts.contains(bytes)
        if inUCI { allUCI[item.label, default: 0] += 1 }
        if index.isMultiple(of: 2) { continue }
        if inUCI { heldUCI[item.label, default: 0] += 1 }
        if tuning.contains(bytes) { heldTuning[item.label, default: 0] += 1 }
        else { remaining.append(item) }
    }
    let subset = evaluate(remaining, source: "Mishra and Soni, odd rows excluding exact matches to even rows", license: "CC BY 4.0")
    return SplitAudit(heldOutMatchingTuning: heldTuning, heldOutMatchingUCI: heldUCI,
                      allMatchingUCI: allUCI, heldOutWithoutTuningMatches: subset)
}

/// A deterministic, synthetic exercise of the same parser, split and scorer.
/// This does not estimate performance on real correspondence.
func protectionFixture() -> Int32 {
    let uci = "ham\tSee you on Sunday.\r\nspam\tYou have won.\r\n"
    let quoted = "ham,\"Meet at \"\"Rose\"\",\r\nat noon.\""
    let sms = ["LABEL,TEXT", quoted, quoted, "Smishing,Pay the $2 customs fee before midnight.",
               "smishing,Reply with the 6-digit code.", "spam,You have won.", "Spam,You have won."].joined(separator: "\r\n")
    guard let items = readItems(uci, sms), items.uci.count == 2, items.sms.count == 6,
          items.sms[0].text == "Meet at \"Rose\",\r\nat noon.",
          readItems(uci, "LABEL,TEXT\nham,A\nspam") == nil,
          readItems(uci, "LABEL,TEXT\nunknown,A") == nil,
          readItems(uci, "LABEL,TEXT\nham,\"Missing quote") == nil,
          readItems(uci, "LABEL,TEXT\nham,\"Closed\"extra") == nil,
          readItems("bad row", sms) == nil else {
        print("Protection fixture failed while reading labels and rows")
        return 1
    }
    let audit = auditSplit(items.uci, items.sms)
    let subset = audit.heldOutWithoutTuningMatches.labels
    let all = evaluate(items.sms, source: "Synthetic", license: "Project fixture").labels
    guard audit.heldOutMatchingTuning == ["ham": 1, "spam": 1],
          audit.heldOutMatchingUCI == ["spam": 1], audit.allMatchingUCI == ["spam": 2],
          subset.count == 1, subset["smishing"]?.messages == 1,
          subset["smishing"]?.atLeastStrong == 1, all["smishing"]?.atLeastStrong == 2,
          all["spam"]?.atLeastWorthChecking == 2, all["spam"]?.atLeastStrong == 0,
          all["ham"]?.atLeastWorthChecking == 0 else {
        print("Protection fixture failed while comparing or scoring rows")
        return 1
    }
    print("Protection fixture passed")
    return 0
}

func protection(_ args: [String]) -> Int32 {
    guard args.count == 3, let uci = try? String(contentsOfFile: args[0], encoding: .utf8),
          let mishra = try? String(contentsOfFile: args[1], encoding: .utf8) else {
        print("Usage: aegis-bench protection <SMSSpamCollection> <Dataset_5971.csv> <output.json>")
        return 2
    }
    guard let (a, b) = readItems(uci, mishra), a.count == 5_574, b.count == 5_971 else {
        print("Expected 5,574 UCI rows and 5,971 Mishra-Soni rows with valid labels and nonempty text")
        return 2
    }
    let corpora = [
        evaluate(a, source: "UCI SMS Spam Collection (Almeida, Gómez Hidalgo and Yamakami 2011)", license: "CC BY 4.0"),
        // The original row split is retained for comparison. Report its
        // overlap separately, since some messages occur in both halves.
        evaluate(b.enumerated().filter { $0.offset % 2 == 0 }.map(\.element),
                 source: "SMS Phishing Dataset (Mishra and Soni 2022), doi:10.17632/f45bkkt8pr.1, even rows (used for tuning)", license: "CC BY 4.0"),
        evaluate(b.enumerated().filter { $0.offset % 2 == 1 }.map(\.element),
                 source: "SMS Phishing Dataset (Mishra and Soni 2022), doi:10.17632/f45bkkt8pr.1, odd rows (held out)", license: "CC BY 4.0"),
    ]
    let all = (a + b).map(\.1), checker = MessageChecker()
    let t = ContinuousClock.now
    for text in all { _ = checker.assess(text) }
    let c = (ContinuousClock.now - t).components
    let micro = (Double(c.seconds) * 1e6 + Double(c.attoseconds) * 1e-12) / Double(all.count)
    let thresholds = Dictionary(uniqueKeysWithValues: Concern.allCases.map { level in
        ("\(level)", (0...20).first { MessageChecker.concern(for: $0) == level } ?? -1)
    })
    guard micro.isFinite, micro > 0 else { print("Invalid timing measurement"); return 1 }
    let result = ProtectionResult(thresholds: thresholds, corpora: corpora, splitAudit: auditSplit(a, b),
                                  microsecondsPerMessage: micro)
    for corpus in corpora {
        print(corpus.source)
        for (label, r) in corpus.labels.sorted(by: { $0.key < $1.key }) {
            func pct(_ n: Int) -> String { String(format: "%5.1f%%", 100 * Double(n) / Double(max(r.messages, 1))) }
            print("  \(pad(label, 10)) n=\(pad(String(r.messages), 5)) anyCue \(pct(r.anyCue))  worth+ \(pct(r.atLeastWorthChecking))  strong+ \(pct(r.atLeastStrong))  links \(pct(r.withLink))")
        }
    }
    print(String(format: "%.1f µs per message", micro))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? encoder.encode(result),
          (try? data.write(to: URL(fileURLWithPath: args[2]), options: .atomic)) != nil else { return 1 }
    return 0
}
