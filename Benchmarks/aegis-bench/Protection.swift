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
    var microsecondsPerMessage: Double
}

/// RFC 4180 rows: quoted fields may contain commas, quotes and line breaks.
func csvRows(_ text: String) -> [[String]] {
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
    var it = Array(text.unicodeScalars).makeIterator()
    var pending: Unicode.Scalar? = nil
    func next() -> Unicode.Scalar? { if let p = pending { pending = nil; return p }; return it.next() }
    while let c = next() {
        if quoted {
            if c == "\"" {
                if let d = next() { if d == "\"" { field.unicodeScalars.append(d) } else { quoted = false; pending = d } }
                else { quoted = false }
            } else { field.unicodeScalars.append(c) }
        } else if c == "\"" && field.isEmpty { quoted = true }
        else if c == "," { row.append(field); field = "" }
        else if c == "\n" || c == "\r" {
            if c == "\r", let d = next(), d != "\n" { pending = d }
            row.append(field); field = ""
            if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
            row = []
        } else { field.unicodeScalars.append(c) }
    }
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

func readText(_ path: String) -> String? {
    (try? String(contentsOfFile: path, encoding: .utf8)) ?? (try? String(contentsOfFile: path, encoding: .isoLatin1))
}

func protection(_ args: [String]) -> Int32 {
    guard args.count == 3, let uci = readText(args[0]), let mishra = readText(args[1]) else {
        print("Usage: aegis-bench protection <SMSSpamCollection> <Dataset_5971.csv> <output.json>")
        return 2
    }
    let a = uci.split(whereSeparator: \.isNewline).compactMap { line -> (String, String)? in
        let p = line.split(separator: "\t", maxSplits: 1)
        return p.count == 2 ? (String(p[0]), String(p[1])) : nil
    }
    let rows = csvRows(mishra)
    guard let header = rows.first, let li = header.firstIndex(of: "LABEL"), let ti = header.firstIndex(of: "TEXT") else {
        print("Unexpected Mishra-Soni header"); return 2
    }
    let b = rows.dropFirst().compactMap { r -> (String, String)? in
        r.count > max(li, ti) ? (r[li].lowercased().trimmingCharacters(in: .whitespaces), r[ti]) : nil
    }
    let corpora = [
        evaluate(a, source: "UCI SMS Spam Collection (Almeida, Gómez Hidalgo and Yamakami 2011)", license: "CC BY 4.0"),
        // Rules were revised while reading even rows only. Odd rows were not read.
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
    let result = ProtectionResult(thresholds: thresholds, corpora: corpora, microsecondsPerMessage: micro)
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
    guard let data = try? encoder.encode(result), (try? data.write(to: URL(fileURLWithPath: args[2]))) != nil else { return 1 }
    return 0
}
