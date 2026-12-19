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

    /// Measured in run 50433152601. A slow iPhone drag moves the page ten
    /// points less than the finger, with no movement after it stops.
    static func travel(for shift: CGFloat) -> CGFloat {
        shift + (shift < 0 ? -10 : 10)
    }

    /// Start and end of one sweep drag. It moves less than the visible height,
    /// so neighbouring stops always share content, in any orientation.
    static func dragPath(in view: CGRect) -> (low: CGFloat, high: CGFloat) {
        (view.minY + view.height * 0.82, view.minY + view.height * 0.18)
    }

    /// The smallest move that leaves no line of words across the top edge.
    /// Positive moves further down the page. Nil means nothing needs to move,
    /// or that the words are too tall to clear within the allowed distance.
    static func clearTop(_ words: [CGRect], top: CGFloat, back: CGFloat, forward: CGFloat) -> CGFloat? {
        func cut(_ shift: CGFloat) -> Bool {
            words.contains { $0.minY - shift < top - 1 && $0.maxY - shift > top + 1 }
        }
        guard cut(0) else { return nil }
        let moves = words.flatMap { [$0.minY - top - 4, $0.maxY - top + 4] }
        return moves.filter { $0 >= -max(0, back) && $0 <= max(0, forward) && !cut($0) }.min { abs($0) < abs($1) }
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

/// A role remains constant as a gesture changes the measured offset.
/// The entire inventory must belong to the destination, even during a push.
enum AuditAreas {
    static func prefix(_ role: String) -> String { "aegisArea:\(role)|" }

    /// Only an interrupted service request with no findings can be repeated.
    /// Exact identity includes every page, offset, content size and inset.
    static func sameContrastRequest(error: NSError, findings: Int, before: [String], after: [String]) -> Bool {
        error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 &&
            findings == 0 && !before.isEmpty && before == after &&
            before.allSatisfy { parse($0)?.1.mobile != nil }
    }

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
