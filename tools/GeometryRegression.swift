import Foundation

@main
enum GeometryRegression {
    static func main() {
        // 49537135926. The Mac application exposed no frame. Its window did.
        let mac = CGRect(x: 22, y: 31, width: 980, height: 674)
        let scroll = CGRect(x: 22, y: 83, width: 980, height: 622)
        precondition(AuditGeometry.viewport(area: scroll, window: .null, bar: nil) == nil)
        precondition(AuditGeometry.viewport(area: scroll, window: mac, bar: nil) == scroll)
        let story = CGRect(x: 192, y: 702, width: 640, height: 86)
        precondition(!AuditGeometry.containsCenter(story, in: scroll))
        precondition(AuditGeometry.containsCenter(story.offsetBy(dx: 0, dy: -160), in: scroll))
        let phone = CGRect(x: 0, y: 0, width: 402, height: 874)
        let bar = CGRect(x: 0, y: 58, width: 402, height: 54)
        precondition(AuditGeometry.viewport(area: phone, window: phone, bar: bar)?.minY == 112)
        let keyboard = CGRect(x: 0, y: 550, width: 402, height: 324)
        let visible = AuditGeometry.viewport(area: phone, window: phone, bar: bar, keyboard: keyboard)!
        precondition(visible.minY == 112 && visible.maxY == 550)
        precondition(visible.minY + visible.height * 0.73 < keyboard.minY)
        precondition(!AuditGeometry.containsCenter(CGRect(x: 20, y: 570, width: 362, height: 72), in: visible))
        let resized = CGRect(x: 0, y: 112, width: 402, height: 405)
        precondition(AuditGeometry.viewport(area: resized, window: phone, bar: bar, keyboard: keyboard) == resized)
        precondition(AuditGeometry.viewport(area: phone, window: phone, bar: bar, keyboard: phone) == nil)
        for id in ["", "aegisScroll:pending", "aegisScroll:1:-1", "aegisScroll:-8:9",
                   "aegisScroll:100:42", "aegisScroll:0:0:1", "aegisScroll:0:"] {
            precondition(AuditPosition(id) == nil)
        }
        let start = AuditPosition("aegisScroll:0:850")!
        let middle = AuditPosition("aegisScroll:400:850")!
        let last = AuditPosition("aegisScroll:849:850")!
        precondition(start.atTop && !start.atBottom && !last.atTop && last.atBottom)
        precondition(middle.advances(from: start, visibleHeight: 762))
        precondition(last.advances(from: middle, visibleHeight: 762))
        precondition(!last.advances(from: start, visibleHeight: 762))
        precondition(!middle.advances(from: middle, visibleHeight: 762))
        precondition(!start.advances(from: middle, visibleHeight: 762))
        // 49696232845, reconstructed from the native frames and offsets.
        // Adding the bars to these effective heights invented 121 and 106 pt.
        let missing = AuditPosition("aegisMobile:-116:695:724:116:34")!
        precondition(missing.atTop && missing.atBottom && missing.end == 0)
        let stops = [-86, 355, 773].map { AuditPosition("aegisMobile:\($0):1933:1074:86:20")! }
        precondition(stops.map { $0.y } == [0, 441, 859])
        precondition(stops.allSatisfy { $0.end == 859 })
        precondition(stops[0].atTop && !stops[1].atBottom && stops[2].atBottom)
        precondition(stops[2].advances(from: stops[1], visibleHeight: 1074))
        precondition(!stops[1].advances(from: stops[1], visibleHeight: 1074))
        precondition(!stops[2].advances(from: AuditPosition("aegisScroll:441:965")!, visibleHeight: 1074))
        precondition(AuditPosition("aegisMobile:780:1933:1074:86:20") == nil)
        precondition(AuditPosition("aegisMobile:0:1933:0:86:20") == nil)
        precondition(AuditPosition("aegisMobile:0:1933:1074:86") == nil)
        precondition(AuditPosition("aegisMobile:-86:1080:1074:86:20")?.atBottom == false)
        // 49739080711: the outgoing result and incoming recovery briefly
        // coexisted. The destination subsequently replaced index zero.
        let result = AuditAreas.parse("aegisArea:result|aegisMobile:-86:1933:1074:86:20")!
        let recovery = AuditAreas.parse("aegisArea:recovery|aegisMobile:-86:850:1074:86:20")!
        precondition(!AuditAreas.ready([result.0, recovery.0], for: "recovery"))
        precondition(!AuditAreas.ready([result.0], for: "recovery"))
        precondition(AuditAreas.ready([recovery.0], for: "recovery"))
        precondition(!AuditAreas.ready(["steps", "steps"], for: "recovery-steps"))
        precondition(AuditAreas.ready(["phone", "guide"], for: "launcher"))
        precondition(!AuditAreas.ready(["guide"], for: "launcher"))
        precondition(!AuditAreas.ready(["phone"], for: "unknown"))
        precondition(AuditAreas.ready(["phone"], for: "payBill-5"))
        precondition(!AuditAreas.ready(["phone"], for: "payBill-6"))
        precondition(AuditAreas.parse("aegisArea:entry|aegisScroll:pending") == nil)
        precondition(AuditAreas.parse("aegisArea:home|aegisScroll:0:809")?.1.end == 809)
        // Observed 49739080711 glyph frame at offset 441 was y=55.5...104.5.
        // At the top it is 410.5...459.5 in content coordinates, below a heading.
        let passage = CGRect(x: 110, y: 366, width: 600, height: 109.5)
        func resting(_ y: CGFloat, from old: CGFloat = 0, region: CGRect = passage) -> CGFloat {
            MessageViewport.restingTop(proposed: y, original: old, passage: region,
                                       height: 1074, contentHeight: 1933)
        }
        let settled = resting(441)
        precondition(410.5 - 441 < 0 && 459.5 - 441 > 0)
        precondition(settled == 366 && 410.5 - settled >= 0 && 459.5 - settled < 1074)
        precondition(resting(410, from: settled) == passage.maxY)
        precondition(resting(0) == 0 && resting(859) == 859 && resting(303) == 303)
        precondition(resting(441, region: .null) == 441)
        precondition(resting(441, region: CGRect(x: 0, y: 120, width: 500, height: 1100)) == 441)
        let short = AuditPosition("aegisScroll:0:0")!
        precondition(short.atTop && short.atBottom)
        print("Viewport and scroll progress regressions passed")
    }
}
