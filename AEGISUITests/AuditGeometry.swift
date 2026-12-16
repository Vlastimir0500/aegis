import Foundation

/// Geometry reported by a real ScrollView, in points. A small tolerance covers
/// fractional offsets and rounding. A stalled gesture is never evidence of an edge.
struct AuditPosition: Equatable {
    let y: Int
    let end: Int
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
        } else {
            guard values.count == 3, values[0] == "aegisScroll",
                  let raw = Int(values[1]), let end = Int(values[2]) else { return nil }
            offset = raw
            limit = end
        }
        guard (0...10_000_000).contains(limit), offset >= -Self.tolerance,
              offset <= limit + Self.tolerance else { return nil }
        y = min(limit, max(0, offset))
        end = limit
    }

    var atTop: Bool { y <= Self.tolerance }
    var atBottom: Bool { end - y <= Self.tolerance }

    /// Use the last audited offset as well as the pre-gesture reading.
    /// Dynamic Type audits can relayout a view between successive gestures.
    func advances(from previous: Self, visibleHeight: CGFloat) -> Bool {
        let distance = y - previous.y
        return abs(end - previous.end) <= Self.tolerance &&
            distance > Self.tolerance && CGFloat(distance) <= visibleHeight * 0.85
    }
}

enum AuditGeometry {
    static func viewport(area: CGRect, window: CGRect, bar: CGRect?, keyboard: CGRect? = nil) -> CGRect? {
        var view = area.intersection(window)
        if let bar, bar.intersects(view), bar.minY <= view.minY + 1 || bar.midY < view.midY {
            let top = max(view.minY, bar.maxY)
            view = CGRect(x: view.minX, y: top, width: view.width, height: max(0, view.maxY - top))
        }
        // A docked keyboard can obscure controls even though the containing
        // ScrollView still reports a full-window frame.
        if let keyboard, keyboard.intersects(view), keyboard.maxY >= view.maxY - 1 {
            view.size.height = max(0, keyboard.minY - view.minY)
        }
        guard !view.isNull, !view.isInfinite, view.height > 80, view.width > 0 else { return nil }
        return view
    }

    static func containsCenter(_ target: CGRect, in viewport: CGRect) -> Bool {
        !target.isEmpty && !target.isInfinite && !viewport.isNull &&
            viewport.contains(CGPoint(x: target.midX, y: target.midY))
    }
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
        case "protection": expected = "protection"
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
