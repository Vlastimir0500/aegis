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
        // 49965567374: the iPhone's AX keyboard ended 58pt above the bottom.
        // A separate 44pt prediction strip occupied y=546...590. Twenty
        // drags started over the keys at y=669.34 and moved no content.
        let nav = CGRect(x: 0, y: 62, width: 402, height: 54)
        // 50042445967. The AX scroll frame must itself exclude navigation.
        let safe = CGRect(x: 0, y: 124, width: 402, height: 708)
        precondition(AuditGeometry.bounded(safe, in: phone, below: [nav]))
        precondition(!AuditGeometry.bounded(phone, in: phone, below: [nav]))
        precondition(!AuditGeometry.bounded(.null, in: phone, below: []))
        precondition(!AuditGeometry.bounded(safe.offsetBy(dx: 0, dy: 50), in: phone, below: []))
        precondition(AuditAreas.ready(["protection"], for: "largest-guide"))
        for (before, after) in [(813, 721), (859, 721), (617, 510), (889, 510), (308, 240)] {
            let prior = AuditPosition("aegisMobile:\(before):2000:700:0:0")!
            let moved = AuditPosition("aegisMobile:\(after):2000:700:0:0")!
            precondition(prior.sameMobileStop(as: prior))
            precondition(!moved.sameMobileStop(as: prior))
            precondition(!prior.sameMobileStop(as: AuditPosition("aegisMobile:\(before):2000:690:0:0")!))
        }
        let keys = CGRect(x: 0, y: 590, width: 402, height: 226)
        let entry = AuditAreas.parse("aegisArea:entry|aegisMobile:-116:655:430:116:328")!.1
        let editor = CGRect(x: 36, y: 331.7, width: 330, height: 99)
        let look = CGRect(x: 20, y: 610.667, width: 362, height: 60)
        let typed = AuditGeometry.viewport(area: phone, window: phone, bar: nav,
                                           keyboard: keys, typingPosition: entry)!
        precondition(typed.minY == 116 && typed.maxY == 546 && entry.end == 225)
        precondition(AuditGeometry.viewport(area: phone, window: phone, bar: nav, typingPosition: entry) == typed)
        precondition(AuditGeometry.viewport(area: typed, window: phone, bar: nav, keyboard: keys,
                                            typingPosition: entry) == typed)
        let startX = AuditGeometry.dragX(in: typed, typingOnPhone: true, alternate: false)
        let touch = CGPoint(x: startX, y: typed.minY + typed.height * 0.73)
        precondition(typed.contains(touch) && touch.x > editor.maxX && touch.y < keys.minY)
        precondition(!AuditGeometry.containsCenter(look, in: typed))
        precondition(typed.contains(look.offsetBy(dx: 0, dy: -typed.height * 0.42)))
        precondition(AuditGeometry.dragX(in: typed, typingOnPhone: false, alternate: false) == 100.5)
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
        let frozen = "aegisArea:result|aegisMobile:192:2291:724:116:34"
        let service = "com.apple.xcode.xctest.accessibilityAudit"
        func repeatable(_ after: String, _ findings: Int, _ domain: String, _ code: Int) -> Bool {
            AuditAreas.sameContrastRequest(error: NSError(domain: domain, code: code),
                                           findings: findings, before: frozen, after: after)
        }
        precondition(repeatable(frozen, 0, service, -56))
        precondition(!repeatable(frozen, 1, service, -56))
        precondition(!repeatable(frozen, 0, "other", -56))
        precondition(!repeatable(frozen, 0, service, -55))
        precondition(!repeatable(frozen.replacingOccurrences(of: "192", with: "193"), 0, service, -56))
        precondition(!repeatable(frozen.replacingOccurrences(of: "result", with: "entry"), 0, service, -56))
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
        // 49965567374 dark iPhone. At offset 616.67 the heading was entirely
        // inside the toolbar. Preserve the next forward gesture and both ends.
        let example = CGRect(x: 20, y: 396.5, width: 362, height: 134.5)
        let heading = CGRect(x: 20, y: 551, width: 164.67, height: 26.33)
        let instruction = CGRect(x: 20, y: 597.33, width: 320, height: 20.33)
        func phoneStop(_ y: CGFloat, _ old: CGFloat, hint: CGRect = instruction) -> CGFloat {
            MessageViewport.restingTop(proposed: y, original: old, passage: example,
                                       height: 724, contentHeight: 1982, cueInstruction: hint, topInset: 116)
        }
        let first = phoneStop(308, 0)
        let second = phoneStop(616.67, first)
        let third = phoneStop(second + 308, second)
        precondition(first == 308 && second == example.minY)
        precondition(heading.maxY + 116 - 616.67 < 116)
        precondition(heading.minY >= second && instruction.maxY < second + 724)
        precondition(heading.maxY + 116 < third && third - second < 724 * 0.85)
        precondition(phoneStop(0, first) == 0 && phoneStop(1258, third) == 1258)
        precondition(phoneStop(617, first, hint: .null) == 617)
        precondition(phoneStop(617, first, hint: instruction.offsetBy(dx: 0, dy: 350)) == 617)
        precondition(phoneStop(617, first, hint: instruction.offsetBy(dx: 0, dy: -350)) == 617)
        precondition(MessageViewport.restingTop(proposed: 608, original: 304, passage: example,
                                                height: 716, contentHeight: 1982,
                                                cueInstruction: instruction, topInset: 0) == example.minY)
        let short = AuditPosition("aegisScroll:0:0")!
        precondition(short.atTop && short.atBottom)
        print("Viewport and scroll progress regressions passed")
    }
}
