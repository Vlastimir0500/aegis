import Foundation

@main
enum GeometryRegression {
    static func main() {
        pixelContrast()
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
        let touch = CGPoint(x: startX, y: AuditGeometry.dragPath(in: typed).low)
        precondition(typed.contains(touch) && touch.x > editor.maxX && touch.y < keys.minY)
        precondition(!AuditGeometry.containsCenter(look, in: typed))
        precondition(typed.contains(look.offsetBy(dx: 0, dy: -typed.height * 0.6)))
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
        edges()
        let short = AuditPosition("aegisScroll:0:0")!
        precondition(short.atTop && short.atBottom)
        print("Viewport and scroll progress regressions passed")
    }

    /// Recorded frames that stalled an audit, and the landscape gap.
    private static func edges() {
        func frames(_ words: [(CGFloat, CGFloat)]) -> [CGRect] {
            words.map { CGRect(x: 20, y: $0.0, width: 300, height: $0.1) }
        }
        func cost(_ words: [(CGFloat, CGFloat)], _ shift: CGFloat = 0, top: CGFloat = 98, height: CGFloat = 1180) -> Int {
            AuditGeometry.edgeCost(frames(words), shift: shift, top: top, height: height)
        }
        // Every stall that could be measured, as end of text above the screen:
        // 50446934484 and 50437903792 iPad, 50339844948 iPad, 49965567374 iPhone.
        for end in [CGFloat(-3), -2.5, -2] {
            let words = [(end - 24, CGFloat(24)), (38, 60), (118, 60)]
            precondition(cost(words) >= 1000)
            let back = AuditGeometry.place(frames(words), top: 98, height: 1180, at: 240, allowed: 198...240)!
            precondition(back < 0 && back >= -8 && cost(words, back) == 0)
        }
        // Completed requests with text at these distances.
        for end in [CGFloat(-7.5), -5, 0, 2.5, 8] { precondition(cost([(end - 24, 24)]) == 0) }
        // The checked message must not be cut where another offset exists.
        let message = frames([(130, 99)])
        precondition(AuditGeometry.edgeCost(message, whole: message, shift: 30, top: 124, height: 874) == 200)
        let cut = frames([(100, 99)])
        precondition(AuditGeometry.place(cut, whole: cut, top: 124, height: 874, at: 500, allowed: 440...560) == -23)
        // Nothing is wrong, so nothing moves.
        precondition(AuditGeometry.place(frames([(60, 40), (130, 40)]), top: 116, height: 874, at: 300, allowed: 240...360) == nil)
        // 50452885108. Short drags gained momentum on a busy host. iPad home
        // moved 140 points where 42 were allowed, dark results 45, and iPhone
        // landscape went from 189 to 311. Each must come back, even if the
        // place it landed on has no problem of its own.
        let calm = frames([(300, 60)])
        precondition(AuditGeometry.place(calm, top: 98, height: 1180, at: 94, allowed: 192...234) == 98)
        precondition(AuditGeometry.place(calm, top: 98, height: 1180, at: 602, allowed: 605...647) == 3)
        let first = AuditPosition("aegisMobile:0:790:296:0:20")!
        let range = AuditGeometry.window(after: first, height: 316)
        precondition(range.contains(189) && !range.contains(311))
        precondition(AuditGeometry.place(calm, top: 78, height: 402, at: 311, allowed: range)! < 0)
        for (y, end, height) in [(0, 5, 750), (0, 72, 1082), (900, 905, 750), (0, 3507, 1082), (430, 1665, 750), (180, 494, 316)] {
            let last = AuditPosition("aegisMobile:\(y):\(end + height):\(height):0:0")!
            let window = AuditGeometry.window(after: last, height: CGFloat(height))
            for offset in [window.lowerBound, window.upperBound] {
                let stop = AuditPosition("aegisMobile:\(offset):\(end + height):\(height):0:0")!
                precondition(stop.advances(from: last, visibleHeight: CGFloat(height)))
                precondition(AuditGeometry.seek(from: stop, after: last, height: CGFloat(height)) == .arrived)
            }
        }
        // The end of a page may step back only through blank space.
        precondition(AuditGeometry.blank(below: frames([(998, 60), (1078, 60)]), bottom: 1180) == 42)
        precondition(AuditGeometry.blank(below: frames([(1100, 100)]), bottom: 1180) == 0)
        precondition(AuditGeometry.place(frames([(-26, 24), (1120, 60)]), top: 98, height: 1180, at: 240, allowed: 240...240) == nil)
        debts()
        // 50339844948: 324 points moved through a 296 point landscape view.
        for height in [CGFloat(296), 430, 708, 758, 1054, 1082] {
            let view = CGRect(x: 0, y: 100, width: 402, height: height)
            let path = AuditGeometry.dragPath(in: view)
            precondition(view.contains(CGPoint(x: 9, y: path.low)) && view.contains(CGPoint(x: 9, y: path.high)))
            let moved = Int(path.low - path.high)
            let start = AuditPosition("aegisMobile:0:9000:\(Int(height)):0:0")!
            let next = AuditPosition("aegisMobile:\(moved):9000:\(Int(height)):0:0")!
            precondition(next.advances(from: start, visibleHeight: height))
            precondition(CGFloat(moved) <= height * 0.65)
        }
        let gap = AuditPosition("aegisMobile:324:9000:296:0:0")!
        precondition(!gap.advances(from: AuditPosition("aegisMobile:0:9000:296:0:0")!, visibleHeight: 296))
        // 50437903792. A landscape drag of 18 points moved the page 92 points,
        // and every AX5 audit returned a 7514 point page to its top. The sweep
        // must reach the bottom, share content at every stop and stay bounded.
        for (length, height, loss, slip) in [(7514, 750, 10, 0), (337, 220, 10, 74), (1405, 1082, 22, 0), (240, 1082, 22, 0)] {
            func at(_ y: Int) -> AuditPosition { AuditPosition("aegisMobile:\(y):\(length + height):\(height):0:0")! }
            var last = at(0), stops = 0, gestures = 0
            while !last.atBottom {
                var now = at(0), tries = 0
                search: while true {
                    switch AuditGeometry.seek(from: now, after: last, height: CGFloat(height)) {
                    case .arrived: break search
                    case .flick(let down): now = at(min(length, max(0, now.y + (down ? 1 : -1) * height)))
                    case .drag(let shift):
                        precondition(abs(shift) <= CGFloat(height) * 0.6)
                        let lost = shift > 0 ? -loss : loss
                        now = at(min(length, max(0, now.y + Int(shift) + lost + (tries == 0 ? slip : 0))))
                    }
                    tries += 1
                    precondition(tries < 40)
                }
                precondition(now.advances(from: last, visibleHeight: CGFloat(height)))
                gestures += tries; stops += 1; last = now
            }
            precondition(stops < 24 && gestures < 220)
        }
        let before = AuditPosition("aegisMobile:131:557:220:0:0")!, past = AuditPosition("aegisMobile:337:557:220:0:0")!
        guard case .drag(let back) = AuditGeometry.seek(from: past, after: before, height: 220) else { preconditionFailure() }
        precondition(back < 0)
        precondition(AuditGeometry.travel(for: 235) == 245 && AuditGeometry.travel(for: -80) == -90 &&
                     AuditGeometry.travel(for: -13, loss: 17) == -30)
    }

    /// 50452885108: three findings on text that the screen did not show.
    private static func debts() {
        let pad = CGRect(x: 0, y: 98, width: 820, height: 1082), phone = CGRect(x: 0, y: 124, width: 402, height: 750)
        func text(_ label: String, _ y: CGFloat, _ height: CGFloat, _ view: CGRect, at offset: Int) -> PageText {
            PageText(role: "result", id: "", label: label, frame: CGRect(x: 16, y: y, width: 330, height: height), view: view, offset: offset)
        }
        for (hidden, shown) in [
            (text("Don’t reply", 15, 24, pad, at: 199), text("Don’t reply", 214, 24, pad, at: 0)),
            (text("Addresses", 12.3, 133, phone, at: 5335), text("Addresses", 300.6, 133, phone, at: 5047)),
            (text("Tap a sign", 3.3, 20.3, phone, at: 680), text("Tap a sign", 207.3, 20.3, phone, at: 476)),
        ] {
            var ledger = ContrastLedger()
            precondition(ledger.postpone(hidden, stop: "0-1") && ledger.postpone(hidden, stop: "0-1"))
            ledger.record([hidden], reported: [hidden], stop: "0-1")
            precondition(ledger.hidden.count == 1 && ledger.debts.count == 1)
            // The same words elsewhere on the page pay nothing. Neither does
            // a position where the text is still cut or was reported again.
            ledger.record([text(shown.label, shown.frame.minY + 90, shown.frame.height, shown.view, at: shown.offset)], reported: [], stop: "a")
            ledger.record([text(hidden.label, hidden.frame.minY + 5, hidden.frame.height, hidden.view, at: hidden.offset - 5)], reported: [], stop: "b")
            ledger.record([shown], reported: [shown], stop: "c")
            precondition(ledger.debts.count == 1)
            // A whole text can never be postponed. Its finding fails at once.
            precondition(!ledger.postpone(shown, stop: "c") && ledger.hidden.count == 1)
            ledger.record([shown], reported: [], stop: "d")
            precondition(ledger.debts.isEmpty && ledger.proof(of: hidden)?.stop == "d" && ledger.texts.count == 1)
        }
        // A stop before the finding can be the proof as well.
        var early = ContrastLedger()
        early.record([text("A", 200, 20, phone, at: 0)], reported: [], stop: "opened")
        precondition(early.postpone(text("A", 100, 20, phone, at: 100), stop: "0-1") && early.debts.isEmpty)
        // Text that can never fit, and text cut by less than a point, count now.
        var strict = ContrastLedger()
        precondition(!strict.postpone(text("Tall", 60, 760, phone, at: 10), stop: "0-1"))
        precondition(!strict.postpone(text("Edge", 123.5, 20, phone, at: 10), stop: "0-1"))
        precondition(!strict.postpone(text("None", 60, 0, phone, at: 10), stop: "0-1"))
    }

    /// Draws lines of words as solid strokes and reads them back.
    private static func pixelContrast() {
        typealias Colour = (UInt8, UInt8, UInt8)
        let paper: Colour = (0xF5, 0xF3, 0xEE), ink: Colour = (0x16, 0x20, 0x2A), tint: Colour = (0xE0, 0xEF, 0xEE)
        func read(_ lines: [Colour], paper: Colour = (0xF5, 0xF3, 0xEE), cut: Int = 0,
                  frame: CGRect? = nil) -> PixelContrast.Reading? {
            let width = 120, height = 20 * lines.count + 10
            var pixels = [UInt8]()
            for y in 0..<height {
                for x in 0..<width {
                    let line = y / 20
                    let drawn = line < lines.count && (6..<16).contains(y % 20) && x % 8 < 3 && y >= cut
                    let c = drawn ? lines[line] : paper
                    pixels += [c.0, c.1, c.2, 255]
                }
            }
            return PixelContrast(pixels: pixels, width: width, height: height)!
                .text(in: frame ?? CGRect(x: 0, y: 0, width: width / 2, height: height / 2), scale: 2)
        }
        let dark = read([ink, ink, ink])!
        precondition(dark.lines == 3 && dark.weakest > 12)
        // White words on the dark accent are judged the same way.
        precondition(read([paper, paper], paper: (0x0B, 0x5D, 0x63))!.weakest > PixelContrast.required)
        // One faint line must fail even between two strong lines.
        let faint = read([ink, (0xA8, 0xA8, 0xA8), ink])!
        precondition(faint.lines == 3 && faint.weakest < PixelContrast.required)
        // Words that match the paper, a tint, or a blank frame are not evidence.
        precondition(read([paper]) == nil && read([tint]) == nil)
        // Covered words leave fewer lines. They never count as the full text.
        precondition(read([ink, ink, ink], cut: 20)!.lines == 2)
        // A frame that leaves the screen cannot be measured.
        precondition(read([ink], frame: CGRect(x: 0, y: -10, width: 60, height: 15)) == nil)
        precondition(read([ink], frame: CGRect(x: 0, y: 5, width: 60, height: 40)) == nil)
        precondition(PixelContrast(pixels: [0, 0, 0], width: 1, height: 1) == nil)
    }
}
