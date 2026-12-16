import Foundation

/// Geometry reported by a real ScrollView, in points. A small tolerance covers
/// fractional offsets and rounding. A stalled gesture is never evidence of an edge.
struct AuditPosition: Equatable {
    let y: Int
    let end: Int
    static let tolerance = 2

    init?(_ id: String) {
        let values = id.split(separator: ":", omittingEmptySubsequences: false)
        guard values.count == 3, values[0] == "aegisScroll",
              let offset = Int(values[1]), let limit = Int(values[2]),
              (0...10_000_000).contains(limit), offset >= -Self.tolerance,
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
        return distance > Self.tolerance && CGFloat(distance) <= visibleHeight * 0.85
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
