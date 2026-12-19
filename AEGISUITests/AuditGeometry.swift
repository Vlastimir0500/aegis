import Foundation

/// Geometry reported by a real ScrollView, in points. A small tolerance covers
/// fractional offsets and rounding. A stalled gesture is never evidence of an edge.
struct AuditPosition: Equatable {
    let y: Int
    let end: Int
    struct Container: Equatable {
        let top, height, bottom: Int
    }
    let mobile: Container?
    static let tolerance = 2

    init?(_ id: String) {
        let values = id.split(separator: ":", omittingEmptySubsequences: false)
        let offset: Int
        let limit: Int
        if values.count == 6, values[0] == "aegisMobile" {
            let fields = values.dropFirst().compactMap { Int($0) }
            guard fields.count == 5, fields.allSatisfy({ (-10_000_000...10_000_000).contains($0) }),
                  fields[1] >= 0, fields[2] > 0, fields[3] >= 0, fields[4] >= 0 else { return nil }
            // Normalize contentOffset at the top. The mobile container is the
            // usable height. Adding either inset to the range counts it twice.
            offset = fields[0] + fields[3]
            limit = max(0, fields[1] - fields[2])
            mobile = Container(top: fields[3], height: fields[2], bottom: fields[4])
        } else {
            guard values.count == 3, values[0] == "aegisScroll",
                  let raw = Int(values[1]), let end = Int(values[2]) else { return nil }
            offset = raw
            limit = end
            mobile = nil
        }
        guard (0...10_000_000).contains(limit), offset >= -Self.tolerance,
              offset <= limit + Self.tolerance else { return nil }
        y = min(limit, max(0, offset))
        end = limit
    }

    var atTop: Bool { y <= Self.tolerance }
    var atBottom: Bool { end - y <= Self.tolerance }

    func sameMobileStop(as previous: Self) -> Bool {
        guard let mobile, let prior = previous.mobile else { return false }
        return abs(y - previous.y) <= Self.tolerance && abs(end - previous.end) <= Self.tolerance &&
            abs(mobile.height - prior.height) <= Self.tolerance &&
            abs(mobile.top - prior.top) <= Self.tolerance && abs(mobile.bottom - prior.bottom) <= Self.tolerance
    }

    /// Use the last audited offset as well as the pre-gesture reading.
    /// Dynamic Type audits can relayout a view between successive gestures.
    func advances(from previous: Self, visibleHeight: CGFloat) -> Bool {
        let distance = y - previous.y
        return abs(end - previous.end) <= Self.tolerance &&
            distance > Self.tolerance && CGFloat(distance) <= visibleHeight * 0.85
    }
}

enum AuditGeometry {
    static func bounded(_ area: CGRect, in window: CGRect, below bars: [CGRect]) -> Bool {
        guard !area.isEmpty, !area.isInfinite, !window.isEmpty, !window.isInfinite,
              window.insetBy(dx: -1, dy: -1).contains(area) else { return false }
        return bars.allSatisfy { bar in
            let overlap = area.intersection(bar)
            return overlap.isNull || overlap.height <= 1 || overlap.width <= 1
        }
    }

    static func viewport(area: CGRect, window: CGRect, bar: CGRect?, keyboard: CGRect? = nil,
                         typingPosition: AuditPosition? = nil) -> CGRect? {
        var view = area.intersection(window)
        if let bar, bar.intersects(view), bar.minY <= view.minY + 1 || bar.midY < view.midY {
            let top = max(view.minY, bar.maxY)
            view = CGRect(x: view.minX, y: top, width: view.width, height: max(0, view.maxY - top))
        }
        // The iPhone keyboard exposes separate prediction and key regions.
        // Prefer the actual inset-adjusted container when the AX scroll
        // frame spans it plus both insets. Never subtract the insets twice.
        if let metrics = typingPosition?.mobile,
           abs(CGFloat(metrics.top + metrics.height + metrics.bottom) - area.height) <= 2 {
            view = view.intersection(CGRect(x: area.minX, y: area.minY + CGFloat(metrics.top),
                                            width: area.width, height: CGFloat(metrics.height)))
        }
        if let keyboard, keyboard.intersects(view),
           keyboard.maxY >= view.maxY - 1 || (typingPosition != nil && keyboard.width >= view.width * 0.9) {
            view.size.height = max(0, keyboard.minY - view.minY)
        }
        guard !view.isNull, !view.isInfinite, view.height > 80, view.width > 0 else { return nil }
        return view
    }

    /// Measured in runs 50433152601 and 50446934484. A slow drag moves the page
    /// ten points less than the finger on iPhone and about 17 less on iPad.
    static func travel(for shift: CGFloat, loss: CGFloat = 10) -> CGFloat {
        shift + (shift < 0 ? -loss : loss)
    }

    /// Start and end of one sweep drag. It moves less than the visible height,
    /// so neighbouring stops always share content, in any orientation.
    static func dragPath(in view: CGRect) -> (low: CGFloat, high: CGFloat) {
        (view.minY + view.height * 0.82, view.minY + view.height * 0.18)
    }

    enum Seek: Equatable { case arrived, drag(CGFloat), flick(down: Bool) }

    /// The next gesture toward a stop. The stop lies 60% of a screen below the
    /// last audited one. Arrival needs shared content with that stop, so an
    /// overshoot is brought back and can never leave an unaudited gap.
    static func seek(from current: AuditPosition, after last: AuditPosition, height: CGFloat) -> Seek {
        let target = min(CGFloat(current.end), CGFloat(last.y) + height * 0.6)
        let left = target - CGFloat(current.y)
        if current.advances(from: last, visibleHeight: height), current.atBottom || abs(left) <= height * 0.2 {
            return .arrived
        }
        // Dynamic Type requests can return a long page to its top.
        if abs(left) > height * 2.5 { return .flick(down: left > 0) }
        // A drag loses up to 22 points. Aim past the end of the page, or a
        // short remainder would never be reached. The page stops by itself.
        let aim = target >= CGFloat(current.end) ? left + 40 : left
        return .drag(min(height * 0.6, max(-height * 0.6, aim)))
    }

    /// What is wrong with a stop of a page that moves by `shift`. Frames use
    /// screen coordinates with the screen at zero.
    ///
    /// - A contrast request never finishes, and returns -56, when a text ends
    ///   2 or 3 points above the screen. All six measured stalls had one.
    /// - `whole` names texts that must never be cut by the bar.
    ///
    /// Other hidden text needs no special position. `ContrastLedger` handles it.
    static func edgeCost(_ frames: [CGRect], whole: [CGRect] = [], shift: CGFloat, top: CGFloat, height: CGFloat) -> Int {
        let cut = whole.filter { $0.minY - shift < top - 1 && $0.maxY - shift > top + 1 }.count
        let stalls = frames.filter { !$0.isEmpty && hangs(start: $0.minY - shift, end: $0.maxY - shift, height: height) }.count
        return 1000 * stalls + 200 * cut
    }

    /// The bottom edge is included as a precaution. No stall was seen there.
    private static func hangs(start: CGFloat, end: CGFloat, height: CGFloat) -> Bool {
        (end > -4.5 && end < -0.4) || (start - height > 0.4 && start - height < 4.5)
    }

    /// The smallest move to the best offset inside `allowed`. Nil means that
    /// the page may stay. A page outside the range must always come back, so
    /// a drag that gained momentum on a slow host is corrected, not accepted.
    static func place(_ frames: [CGRect], whole: [CGRect] = [], top: CGFloat, height: CGFloat,
                      at offset: Int, allowed: ClosedRange<Int>) -> CGFloat? {
        func cost(_ shift: Int) -> Int { edgeCost(frames, whole: whole, shift: CGFloat(shift), top: top, height: height) }
        guard let best = allowed.map({ $0 - offset }).map({ ($0, cost($0)) })
            .min(by: { ($0.1, abs($0.0)) < ($1.1, abs($1.0)) }) else { return nil }
        if allowed.contains(offset), cost(0) <= best.1 { return nil }
        return CGFloat(best.0)
    }

    /// Offsets at which a sweep may stop after `last`. They share content with
    /// the last stop, and the end of a page is always one of its own stops.
    static func window(after last: AuditPosition, height: CGFloat) -> ClosedRange<Int> {
        let target = min(CGFloat(last.end), CGFloat(last.y) + height * 0.6)
        let low = Int((target - height * 0.2).rounded(.up)), high = Int((target + height * 0.2).rounded(.down))
        let first = max(last.y + AuditPosition.tolerance + 1, low)
        return min(first, last.end)...max(min(first, last.end), min(high, last.end))
    }

    /// Blank space under the last element at the end of a page. The audit may
    /// step back through this space only, so everything there stays visible.
    static func blank(below frames: [CGRect], bottom: CGFloat) -> CGFloat {
        guard let last = frames.filter({ !$0.isEmpty }).map(\.maxY).max() else { return 0 }
        return max(0, (bottom - last).rounded(.down))
    }

    static func containsCenter(_ target: CGRect, in viewport: CGRect) -> Bool {
        !target.isEmpty && !target.isInfinite && !viewport.isNull &&
            viewport.contains(CGPoint(x: target.midX, y: target.midY))
    }

    /// A vertical gesture after typing must start outside the multiline field.
    /// The narrowest phone page still leaves a 12pt trailing margin.
    static func dragX(in view: CGRect, typingOnPhone: Bool, alternate: Bool) -> CGFloat {
        if typingOnPhone { return view.maxX - min(10, view.width / 2) }
        return view.minX + view.width * (alternate ? 0.72 : 0.25)
    }
}

/// One text of a page, with the part of the screen that shows the page.
struct PageText {
    let role: String, id: String, label: String
    let frame: CGRect, view: CGRect
    let offset: Int

    /// Its place on the page does not change while the page scrolls. Two texts
    /// with the same words are therefore never confused with each other.
    var top: CGFloat { frame.minY - view.minY + CGFloat(offset) }
    var isWhole: Bool { !frame.isEmpty && view.insetBy(dx: -1, dy: 0).contains(frame) }
    var fits: Bool { !frame.isEmpty && frame.height <= view.height - 2 && frame.width <= view.width + 2 }
    /// More than rounding is missing from the screen.
    var isCut: Bool { !frame.isEmpty && !view.insetBy(dx: -1, dy: -1).contains(frame) }

    func isSame(as other: Self) -> Bool {
        role == other.role && id == other.id && label == other.label && abs(top - other.top) <= 3 &&
            abs(frame.minX - other.frame.minX) <= 3 && abs(frame.height - other.frame.height) <= 3 &&
            abs(frame.width - other.frame.width) <= 3
    }
}

/// Apple's contrast request reads the screen inside the whole frame of a text,
/// also where the bar covers it. Run 50452885108 reported texts for which the
/// saved picture showed the system clock, the title of the bar, or one flat
/// color. Nothing about the text was judged there.
///
/// Such a finding is never dropped. It becomes a debt: the same text must be on
/// screen as a whole during a completed contrast request that does not report
/// it. An unpaid debt fails the test. A finding on a whole text fails at once.
struct ContrastLedger {
    struct Entry {
        let text: PageText, stop: String
    }
    private(set) var hidden: [Entry] = []
    private(set) var clean: [Entry] = []

    /// False means that the finding counts as a failure now.
    mutating func postpone(_ text: PageText, stop: String) -> Bool {
        guard text.isCut, text.fits else { return false }
        if !hidden.contains(where: { $0.stop == stop && $0.text.isSame(as: text) }) {
            hidden.append(Entry(text: text, stop: stop))
        }
        return true
    }

    /// Call only after the request at this stop has completed.
    mutating func record(_ texts: [PageText], reported: [PageText], stop: String) {
        for text in texts where text.isWhole && !reported.contains(where: { $0.isSame(as: text) }) {
            clean.append(Entry(text: text, stop: stop))
        }
    }

    func proof(of text: PageText) -> Entry? { clean.first { $0.text.isSame(as: text) } }

    /// Every hidden text once, with or without its proof.
    var texts: [PageText] {
        hidden.reduce(into: []) { list, entry in
            if !list.contains(where: { $0.isSame(as: entry.text) }) { list.append(entry.text) }
        }
    }
    var debts: [PageText] { texts.filter { proof(of: $0) == nil } }
}

/// A role remains constant as a gesture changes the measured offset.
/// The entire inventory must belong to the destination, even during a push.
enum AuditAreas {
    static func prefix(_ role: String) -> String { "aegisArea:\(role)|" }

    static func parse(_ id: String) -> (String, AuditPosition)? {
        let parts = id.split(separator: "|", maxSplits: 1)
        guard parts.count == 2, parts[0].hasPrefix("aegisArea:"),
              let position = AuditPosition(String(parts[1])) else { return nil }
        let role = String(parts[0].dropFirst("aegisArea:".count))
        guard !role.isEmpty else { return nil }
        return (role, position)
    }

    static func ready(_ roles: [String], for screen: String) -> Bool {
        let expected: String
        switch screen {
        case "home", "home-with-trusted", "largest-home", "mac-home": expected = "home"
        case "check-strong", "message-cues", "no-cues", "dark-protection", "largest-protection", "mac-check": expected = "result"
        case "message-check", "example-options", "missing-message": expected = "entry"
        case "recovery": expected = "recovery"
        case "recovery-steps", "landscape-first-aid", "mac-first-aid": expected = "steps"
        case "trusted-empty", "trusted-saved": expected = "trusted"
        case "trusted-text-review": expected = "recipient"
        case "protection", "largest-guide": expected = "protection"
        case "independence", "empty-progress": expected = "progress"
        case "independence-explained": expected = "explanation"
        case "settings", "mac-settings": expected = "settings"
        case "story-message": expected = "storyMessage"
        case "story-cues": expected = "storyCues"
        case "story-between": expected = "between"
        case "story-finale": expected = "finale"
        case "drill", "drill-feedback": expected = "drill"
        case "introduction": expected = "intro"
        case "summary", "stopped": expected = "summary"
        default:
            let named = ["launcher", "launcher-demonstrated", "list", "keypad", "review", "confirmation",
                         "story-correction", "story-help-repeated", "largest-keypad", "dark-message",
                         "landscape-bill", "mac-guidance", "mac-list"]
            let counts = ["videoCall": 5, "deliveryMessage": 5, "payBill": 5, "unfamiliarScreen": 3]
            let step = screen.split(separator: "-")
            if !named.contains(screen) {
                guard step.count == 2, let limit = counts[String(step[0])],
                      let number = Int(step[1]), (1...limit).contains(number) else { return false }
            }
            // Rehearsals have one scrolling phone, one combined page, or
            // two independent areas. A lone guide is never a complete screen.
            return roles == ["combined"] || roles == ["phone"] || roles.sorted() == ["guide", "phone"]
        }
        return roles == [expected]
    }
}
