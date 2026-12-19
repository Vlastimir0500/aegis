import XCTest
#if os(iOS)
import UIKit
#endif

/// Drives the real app. Each test attaches screenshots as evidence.
@MainActor
final class AEGISUITests: XCTestCase {
    private var app: XCUIApplication!
    /// Contrast findings on hidden text of the current page, until it is shown.
    private var ledger = ContrastLedger()

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        // XCTest traces every accessibility query into the app's log. That was
        // 81 MB in run 50473129879 and took CPU time from a starved host.
        app.launchEnvironment["OS_ACTIVITY_MODE"] = "disable"
    }

    #if os(iOS)
    /// Close the app here, so that the work it causes on the Home Screen falls
    /// between two tests and not into the next launch.
    override func tearDown() async throws {
        if app.state != .notRunning { app.terminate() }
    }
    #endif

    private func launch(_ extra: [String] = []) {
        #if os(iOS)
        waitForQuietHost("launch", samples: 3, every: 1)
        #endif
        app.launchArguments += extra
        app.launch()
    }

    #if os(iOS)
    /// Run 50473129879: after a rotation the simulator redrew its wallpapers
    /// for minutes. The next app was running, but XCTest heard of it two minutes
    /// late and gave up. One audit request on iPhone expired while the host
    /// needed over 30 seconds to list its processes. The other 289 took less
    /// than four. Wait for free CPU time before a launch and before each audited
    /// stop. This repeats nothing, and after the limit the test decides.
    private func waitForQuietHost(_ purpose: String, samples: Int, every interval: Double) {
        let start = ProcessInfo.processInfo.systemUptime
        var calm = 0, idle = 0.0, before = Self.hostTicks()
        while calm < samples, ProcessInfo.processInfo.systemUptime - start < 180 {
            Thread.sleep(forTimeInterval: interval)
            let now = Self.hostTicks()
            guard let a = before, let b = now, b.total > a.total else { break }
            idle = Double(b.idle - a.idle) / Double(b.total - a.total)
            calm = idle >= 0.3 ? calm + 1 : 0
            before = now
        }
        let waited = ProcessInfo.processInfo.systemUptime - start
        if waited > 2 || calm < samples {
            print("AEGIS_HOST [\(purpose)] waited=\(Int(waited)) idle=\(Int(idle * 100)) calm=\(calm == samples)")
        }
    }

    private static func hostTicks() -> (idle: UInt64, total: UInt64)? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return (UInt64(t.2), UInt64(t.0) + UInt64(t.1) + UInt64(t.2) + UInt64(t.3))
    }
    #endif

    private func tap(_ id: String, afterTyping: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let e = app.descendants(matching: .any)[id].firstMatch
        guard e.exists || e.waitForExistence(timeout: 10) else {
            photo("audit-missing-\(id)")
            XCTFail("missing \(id)", file: file, line: line)
            return
        }
        // AppKit can report a partly obscured button as hittable even when
        // its click point is below the scroll area. Check both conditions.
        let owner = app.scrollViews.containing(.any, identifier: id).firstMatch
        let inScroll = owner.exists
        var reached = false
        for attempt in 0...20 {
            let frame = e.frame
            let view = inScroll ? viewport(of: owner, afterTyping: afterTyping) : windowFrame
            if AuditGeometry.containsCenter(frame, in: view), e.isEnabled, e.isHittable {
                reached = true
                break
            }
            guard inScroll, !view.isNull, attempt < 20 else { break }
            let down = frame.isEmpty || frame.midY > view.midY
            drag(owner, in: view, down: down, afterTyping: afterTyping)
        }
        guard reached else {
            photo("audit-unreachable-\(id)")
            XCTFail("unreachable \(id) at \(e.frame)", file: file, line: line)
            return
        }
        #if os(macOS)
        e.click()
        #else
        e.tap()
        #endif
    }

    /// Waits until AEGIS has given its help for the current step, so that the
    /// result does not depend on how fast the machine runs.
    private func waitForHelp(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.descendants(matching: .any)["hint"].firstMatch.waitForExistence(timeout: 15), "no help arrived", file: file, line: line)
    }

    private func goBack() {
        #if os(macOS)
        app.toolbars.buttons.firstMatch.click()
        #else
        app.navigationBars.buttons.element(boundBy: 0).tap()
        #endif
    }

    private func photo(_ name: String) {
        #if os(macOS)
        let window = app.windows.firstMatch
        let shot = XCTAttachment(screenshot: window.exists ? window.screenshot() : app.screenshot())
        #else
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        #endif
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var windowFrame: CGRect {
        #if os(macOS)
        return app.windows.firstMatch.frame
        #else
        return app.frame
        #endif
    }

    private func viewport(of area: XCUIElement, afterTyping: Bool = false) -> CGRect {
        var barFrame: CGRect?
        var keyboardFrame: CGRect?
        var typingPosition: AuditPosition?
        #if os(iOS)
        let bar = app.navigationBars.firstMatch
        if bar.exists { barFrame = bar.frame }
        if afterTyping {
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists { keyboardFrame = keyboard.frame }
            typingPosition = AuditAreas.parse(area.identifier)?.1
            guard typingPosition?.mobile != nil else { return .null }
        }
        #endif
        return AuditGeometry.viewport(area: area.frame, window: windowFrame, bar: barFrame,
                                      keyboard: keyboardFrame, typingPosition: typingPosition) ?? .null
    }

    /// Static addresses deliberately reject taps. Reveal the actual words
    /// before recording them, without activating a link or any adjacent action.
    private func photo(_ name: String, showing id: String) throws {
        let target = app.descendants(matching: .any)[id].firstMatch
        let area = app.scrollViews.containing(.any, identifier: id).firstMatch
        guard target.waitForExistence(timeout: 10), area.exists else {
            photo("audit-missing-\(name)")
            XCTFail("Cannot locate \(id) for \(name)")
            return
        }
        for attempt in 0...40 {
            let view = viewport(of: area)
            let frame = target.frame
            if AuditGeometry.containsCenter(frame, in: view) {
                photo(name)
                return
            }
            guard attempt < 40, !view.isNull else { break }
            drag(area, in: view, down: frame.midY > view.midY)
        }
        photo("audit-unreachable-\(name)")
        XCTFail("\(id) is outside the captured viewport for \(name)")
    }

    private func text(_ id: String) -> String {
        let e = app.descendants(matching: .any)[id].firstMatch
        guard e.waitForExistence(timeout: 10) else {
            photo("audit-missing-\(id)")
            XCTFail("missing \(id)")
            return ""
        }
        let label = e.label
        let value = e.value as? String ?? ""
        print("AX [\(id)] label=\(String(reflecting: label)) value=\(String(reflecting: value))")
        // macOS often reports a static text's words as its value, not its label.
        return label.isEmpty ? value : label
    }

    /// The defining moment, end to end, by tapping like a person.
    func testStoryEndsWithoutHelpForSomeoneWhoManagesAlone() {
        launch()
        photo("01-home")
        tap("story")
        XCTAssertTrue(app.buttons["storyLook"].waitForExistence(timeout: 30), "Story message did not become interactive")
        photo("02-story-message")
        tap("storyLook"); photo("03-story-cues")
        tap("tryFirst")
        for run in 1...4 {
            photo("04-phone-\(run)")
            tap("own"); tap("parcel"); tap("none")
            if run < 4 { photo("05-between-\(run)"); tap("nextPhone") }
        }
        XCTAssertTrue(app.descendants(matching: .any)["finale"].firstMatch.waitForExistence(timeout: 10))
        photo("06-finale")
        let headline = text("finale")
        XCTAssertTrue(headline.contains("needed nothing"), headline)
        let report = text("storyAlone")
        XCTAssertTrue(report.contains("3 of 3"), "Unexpected independence report: \(String(reflecting: report))")
        tap("finishStory"); tap("progress")
        XCTAssertTrue(text("emptyProgress").contains("separate"), "story changed saved practice")
    }

    func testStoryKeepsHelpForSomeoneWhoStruggles() {
        launch()
        tap("story"); tap("storyLook"); tap("tryFirst")
        for run in 1...4 {
            tap("link"); if run == 1 { photo("07-correction") }
            tap("own"); tap("weather"); tap("parcel"); tap("fee"); tap("none")
            if run < 4 { tap("nextPhone") }
        }
        XCTAssertTrue(text("finale").contains("Help stayed"), text("finale"))
        photo("08-finale-help-stayed")
    }

    /// Someone who waits to be shown every step finishes, and is told plainly
    /// that this was with help.
    func testSendMoneyWithHelpOnEveryStep() {
        launch()
        tap("sendMoney"); photo("09-introduction"); tap("begin")
        tap("help"); tap("help"); tap("help")
        waitForHelp(); photo("10-demonstration")
        tap("pay"); waitForHelp(); photo("11-people"); tap("patel")
        waitForHelp(); tap("key2"); tap("key5"); photo("12-keypad"); tap("next")
        waitForHelp(); photo("13-review"); tap("right")
        waitForHelp(); tap("send")
        XCTAssertEqual(text("headline"), "You finished. Next time, help will wait a little longer.")
        photo("14-summary")
        tap("done"); tap("progress"); photo("15-independence")
        XCTAssertTrue(text("measurable").contains("45"), "only practiced performance is measured")
    }

    /// The same task by someone who asks to try first and needs nothing.
    func testSendMoneyAlone() {
        launch()
        tap("settings"); photo("16-settings")
        tap("Longer"); tap("Let me try first")
        goBack()
        tap("sendMoney"); tap("begin")
        tap("pay"); tap("patel"); tap("key2"); tap("key5"); tap("next"); tap("right"); tap("send")
        XCTAssertEqual(text("headline"), "You did every step on your own.")
    }

    /// Practice is kept after leaving with the back button, and the next visit
    /// explains what changed.
    func testLeavingKeepsPracticeAndChangesAreExplained() {
        launch()
        tap("videoCall"); tap("begin"); tap("video"); tap("rosa")
        goBack()
        tap("progress")
        XCTAssertTrue(app.staticTexts["What you can do"].waitForExistence(timeout: 5), "practice was lost")
        goBack()
        for _ in 0..<3 {
            tap("videoCall"); tap("begin")
            for id in ["video", "rosa", "mic", "camera", "end"] { tap(id) }
            _ = text("headline")
            if app.descendants(matching: .any)["changes"].firstMatch.exists { photo("27-explained-changes"); return }
            tap("done")
        }
        XCTFail("help never changed, so nothing was explained")
    }

    func testStoppingIsAlwaysPossible() {
        launch()
        tap("sendMoney"); tap("begin"); tap("leave")
        XCTAssertEqual(text("headline"), "Stopping is fine. It will be here when you want it.")
    }

    func testCorrectingAnAmountAndTryingAgain() {
        launch()
        tap("sendMoney"); tap("begin")
        waitForHelp(); tap("pay"); waitForHelp(); tap("patel")
        waitForHelp(); tap("key2"); tap("key4"); tap("next")
        XCTAssertTrue(text("note").contains("25 dollars"))
        photo("28-check-amount")
        tap("erase"); tap("key5"); tap("next")
        waitForHelp(); tap("right"); waitForHelp(); tap("send")
        XCTAssertEqual(text("headline"), "You finished with help. You can try again whenever you like.")
        tap("again")
        XCTAssertTrue(app.buttons["begin"].waitForExistence(timeout: 5))
    }

    func testMessageCheckNeverGivesAVerdict() {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("Final notice. Pay the $2 customs fee at larkpost-fees.example")
        tap("look", afterTyping: true)
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
        photo("17-message-cues")
        tap("editMessage")
        XCTAssertFalse(app.descendants(matching: .any)["concernTitle"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["messageText"].firstMatch.waitForExistence(timeout: 5))
        tap("look")
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
    }

    func testDrill() {
        launch()
        tap("drill")
        for i in 0..<8 { if i == 0 { photo("18-drill") }; tap("drillCheck"); if i == 0 { photo("19-drill-feedback") }; tap("drillNext") }
        XCTAssertTrue(text("drillSummary").contains("8"))
        photo("29-drill-summary")
        tap("drillDone")
    }

    /// A text with a borrowed name in its link, then first aid and a person to ask.
    func testProtectionFromCheckToSomeoneToAsk() throws {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("USPS: your parcel is on hold. Pay the $1.99 fee at usps-redelivery.com/pay within 24 hours.")
        tap("look", afterTyping: true)
        XCTAssertTrue(text("concernTitle").contains("Stop and check first"), text("concernTitle"))
        XCTAssertTrue(text("linkDestination").contains("usps-redelivery.com"), text("linkDestination"))
        XCTAssertFalse(app.links["linkDestination"].exists)
        XCTAssertFalse(app.links["markedMessage"].exists)
        try photo("33-check-link", showing: "linkDestination")
        tap("cue-urgency")
        #if os(iOS)
        XCTAssertTrue(app.buttons["cue-urgency"].isSelected, "tapping a sign should mark it")
        #endif
        photo("34-marked-words")
        tap("openRecovery")
        tap("mishap-paidByCard")
        tap("step-0")
        XCTAssertTrue(text("recoveryProgress").contains("1 of 5"), text("recoveryProgress"))
        photo("35-recovery-steps")
        goBack(); goBack(); goBack()
        tap("trusted")
        tap("trustedName"); app.typeText("Maria")
        tap("trustedPhone", afterTyping: true); app.typeText("5550100")
        tap("saveTrusted", afterTyping: true)
        XCTAssertTrue(app.descendants(matching: .any)["trustedPerson0"].firstMatch.waitForExistence(timeout: 5), "person not saved")
        photo("36-someone-to-ask")
        goBack()
        XCTAssertTrue(app.descendants(matching: .any)["homeCallTrusted"].firstMatch.waitForExistence(timeout: 5), "home should offer the call")
        tap("protectionSetup")
        #if os(iOS)
        let guideRow = app.buttons["setting-unknownSenders"].firstMatch
        XCTAssertTrue(guideRow.waitForExistence(timeout: 5))
        XCTAssertFalse(guideRow.isSelected)
        #endif
        tap("setting-unknownSenders")
        #if os(iOS)
        XCTAssertTrue(guideRow.isSelected, "A reviewed guide row must be selected")
        #endif
        photo("37-iphone-protection")
        tap("setting-unknownSenders")
        #if os(iOS)
        XCTAssertFalse(guideRow.isSelected, "A second tap must remove the review mark")
        #endif
        goBack(); tap("checkMessage"); tap("showExamples"); tap("example-m05"); tap("look")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        tap("textTrusted")
        XCTAssertTrue(text("trustedRecipient").contains("5550100"))
        XCTAssertTrue(text("textPrivacy").contains("No message or screenshot"))
        tap("cancelTrusted")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        tap("clearMessage")
        XCTAssertFalse(app.descendants(matching: .any)["concernTitle"].firstMatch.exists)
    }

    #if os(iOS)
    /// Inspect actual AX frames together. Intersecting a scroll view with the
    /// bar for gesture planning alone would conceal a layout regression.
    private func mobileLayout(_ screen: String) throws -> [String: AuditPosition] {
        let window = windowFrame
        var bars: [CGRect] = []
        var areas: [String: AuditPosition] = [:]
        var frames: [CGRect] = []
        var nodes = [try app.snapshot()]
        while let node = nodes.popLast() {
            if node.elementType == .navigationBar { bars.append(node.frame) }
            if node.elementType == .scrollView {
                guard let (role, reading) = AuditAreas.parse(node.identifier),
                      reading.mobile != nil, areas[role] == nil else {
                    throw SweepError.missingArea(node.identifier)
                }
                frames.append(node.frame)
                areas[role] = reading
            }
            nodes.append(contentsOf: node.children)
        }
        guard AuditAreas.ready(areas.keys.sorted(), for: screen) else { throw SweepError.missingArea(screen) }
        for frame in frames where !AuditGeometry.bounded(frame, in: window, below: bars) {
            print("AUDIT [\(screen)] scroll \(frame) outside \(window) or behind \(bars)")
            throw SweepError.invalidViewport(frame)
        }
        return areas
    }
    #endif

    #if os(iOS)
    /// The visible part of every scroll area and what it contains.
    private struct Surface {
        let view: CGRect, role: String
        let words: [(frame: CGRect, label: String)]
        /// Words, buttons, pictures and fields. Each can be audited.
        let frames: [CGRect]
        /// The checked message. Its own assertion forbids cutting it.
        let whole: [CGRect]
        /// The same elements with their place on the page.
        let texts: [PageText]
    }

    private func readingSurface() throws -> [Surface] {
        var surfaces: [Surface] = []
        let window = windowFrame
        func read(_ root: any XCUIElementSnapshot) -> Surface {
            var words: [(frame: CGRect, label: String)] = [], frames: [CGRect] = [], whole: [CGRect] = []
            var texts: [PageText] = []
            let view = root.frame.intersection(window)
            let (role, reading) = AuditAreas.parse(root.identifier).map { ($0.0, $0.1.y) } ?? ("", 0)
            var nodes = [root]
            while let node = nodes.popLast() {
                if node.elementType == .staticText, !node.label.isEmpty { words.append((node.frame, node.label)) }
                if [.staticText, .button, .link, .image, .textView, .textField].contains(node.elementType) {
                    frames.append(node.frame)
                    texts.append(PageText(role: role, id: node.identifier, label: node.label, frame: node.frame, view: view, offset: reading))
                }
                if node.identifier == "markedMessage" { whole.append(node.frame) }
                nodes.append(contentsOf: node.children)
            }
            return Surface(view: view, role: role, words: words, frames: frames, whole: whole, texts: texts)
        }
        var nodes: [any XCUIElementSnapshot] = [try app.snapshot()]
        while let node = nodes.popLast() {
            if node.elementType == .scrollView, AuditAreas.parse(node.identifier) != nil {
                surfaces.append(read(node))
            } else {
                nodes.append(contentsOf: node.children)
            }
        }
        return surfaces
    }

    /// Measure every fully visible piece of text from the screen itself. This
    /// does not use Apple's contrast judgement, and it can only add failures.
    private func verifyPixels(_ screen: String, location: String, surfaces: [Surface]) -> Int {
        let window = windowFrame
        // Redraw upright. A landscape capture can carry its turn as metadata.
        let capture = XCUIScreen.main.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = capture.scale
        format.opaque = true
        format.preferredRange = .standard
        let upright = UIGraphicsImageRenderer(size: capture.size, format: format).image { _ in capture.draw(at: .zero) }
        guard let image = upright.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              (image.width > image.height) == (window.width > window.height) else {
            print("AUDIT [\(screen) \(location)] capture \(capture.size) does not match \(window)")
            XCTFail("The screen capture does not match the window")
            return 1
        }
        var data = [UInt8](repeating: 255, count: image.width * image.height * 4)
        let drawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn, let pixels = PixelContrast(pixels: data, width: image.width, height: image.height) else {
            XCTFail("The screen capture could not be read")
            return 1
        }
        let scale = CGFloat(image.width) / window.width
        var measured = 0, failures = 0, weakest = Double.infinity
        for surface in surfaces {
            for word in surface.words where surface.view.insetBy(dx: -1, dy: 0).contains(word.frame) {
                measured += 1
                let reading = pixels.text(in: word.frame, scale: scale)
                weakest = min(weakest, reading?.weakest ?? 0)
                if let reading, reading.weakest >= PixelContrast.required { continue }
                failures += 1
                let value = reading.map { String(format: "%.2f", $0.weakest) } ?? "no words found"
                print("AUDIT [\(screen) \(location)] pixel contrast \(value) | '\(word.label)' \(word.frame)")
                XCTFail("Pixel contrast \(value) for \(word.label)")
            }
        }
        if failures > 0 { photo("audit-pixels-\(screen)-\(location)") }
        print("AEGIS_PIXELS [\(screen) \(location)] words=\(measured) failures=\(failures) weakest=\(measured == 0 ? "none" : String(format: "%.2f", weakest))")
        return failures
    }

    /// Bring a page to the best offset in a range, and keep correcting until it
    /// is there. A drag can gain momentum on a busy host, so one drag proves
    /// nothing. Only the position changes. Every request still counts.
    private func place(_ screen: String, _ role: String, in allowed: ClosedRange<Int>) throws {
        for _ in 0..<16 {
            let current = try position(role, 0)
            guard let surface = try readingSurface().first(where: { $0.role == role }) else { throw SweepError.missingArea(role) }
            guard let shift = AuditGeometry.place(surface.frames, whole: surface.whole, top: surface.view.minY,
                                                  height: windowFrame.height, at: current.y, allowed: allowed) else { return }
            nudge(try scrollArea(role), by: min(surface.view.height * 0.6, max(-surface.view.height * 0.6, shift)))
        }
        throw SweepError.stalled(screen, 0, try position(role, 0).y)
    }

    /// The same choice where the app itself decides the position: at the end of
    /// a page and after it scrolls to something. At the end, the page may only
    /// step back through the blank margin under its last element.
    private func steady(_ screen: String, _ location: String, role: String) throws {
        let start = try position(role, 0)
        guard !start.atTop, let opened = try readingSurface().first(where: { $0.role == role }) else { return }
        let blank = AuditGeometry.blank(below: opened.frames, bottom: opened.view.maxY)
        let limit = start.atBottom ? Int(min(60, blank)) : 24
        try place(screen, role, in: max(0, start.y - limit)...(start.atBottom ? start.y : min(start.end, start.y + limit)))
        let moved = start.y - (try position(role, 0)).y
        if moved != 0 { print("AEGIS_EDGE [\(screen) \(location)] moved=\(moved) limit=\(limit) end=\(start.atBottom)") }
        if abs(moved) > limit + 1 {
            print("AUDIT [\(screen) \(location)] moved \(moved) points, more than the allowed \(limit)")
            XCTFail("The audit left the position it should examine")
        }
    }

    /// Audit one position that a tap has produced, with its own ledger.
    private func auditHere(_ screen: String, _ location: String, role: String) throws -> Bool {
        ledger = ContrastLedger()
        try steady(screen, location, role: role)
        let passed = try auditPosition(screen, location: location)
        return try showHidden(screen, prefix: location + "-") && passed
    }

    /// Pay every debt. Each text that was reported while hidden is scrolled
    /// into view as a whole and passes a complete audit there, or the test fails.
    private func showHidden(_ screen: String, prefix: String = "") throws -> Bool {
        var clean = true, visits = 0
        while let text = ledger.debts.first {
            visits += 1
            guard visits <= 20 else { throw SweepError.limit(screen, 0) }
            let role = text.role
            var shown = false
            for _ in 0..<40 {
                guard let surface = try readingSurface().first(where: { $0.role == role }),
                      let now = surface.texts.first(where: { $0.isSame(as: text) }) else { break }
                let current = try position(role, 0)
                // Any offset that shows the whole text will do. Aim for the middle.
                let low = Int((now.top + now.frame.height - surface.view.height).rounded(.up)) + 2
                let high = Int(now.top.rounded(.down)) - 2
                let allowed = max(0, min(low, current.end))...max(0, min(max(low, high), current.end))
                let middle = (allowed.lowerBound + allowed.upperBound) / 2, reach = min(60, allowed.count / 4)
                if !allowed.contains(current.y) || !now.isWhole {
                    let shift = CGFloat(middle - current.y), most = surface.view.height * 0.6
                    nudge(try scrollArea(role), by: min(most, max(-most, shift)))
                    continue
                }
                try place(screen, role, in: max(allowed.lowerBound, current.y - reach)...min(allowed.upperBound, current.y + reach))
                shown = true
                break
            }
            guard shown else {
                print("AUDIT [\(screen)] hidden text was never shown: '\(Self.flat(text.label))'")
                photo("audit-hidden-\(screen)-\(visits)")
                XCTFail("A text reported while hidden could not be shown: \(text.label)")
                return false
            }
            let passed = try auditPosition(screen, location: "\(prefix)proof-\(visits)")
            clean = clean && passed
            if ledger.proof(of: text) == nil {
                print("AUDIT [\(screen)] fully shown text is still unproved: '\(Self.flat(text.label))'")
                XCTFail("Contrast is unproved for \(text.label)")
                return false
            }
        }
        for text in ledger.texts {
            if let proof = ledger.proof(of: text) { receipt("AEGIS_SHOWN", screen, proof.stop, proof.text) }
        }
        return clean
    }

    private static func flat(_ label: String) -> String {
        label.components(separatedBy: .newlines).joined(separator: " ")
    }

    /// The release gate repeats the comparison from these numbers.
    private func receipt(_ kind: String, _ screen: String, _ stop: String, _ text: PageText) {
        func n(_ value: CGFloat) -> String { String(format: "%.1f", Double(value)) }
        print("\(kind) [\(screen) \(stop)] area=\(text.role) page=\(n(text.top)) x=\(n(text.frame.minX)) height=\(n(text.frame.height)) " +
              "frame=\(n(text.frame.minY)):\(n(text.frame.maxY)) view=\(n(text.view.minY)):\(n(text.view.maxY)) label='\(Self.flat(text.label))'")
    }

    /// Short slow drags lose some points before the page starts to move.
    private func nudge(_ area: XCUIElement, by shift: CGFloat) {
        let frame = area.frame
        let travel = AuditGeometry.travel(for: shift, loss: UIDevice.current.userInterfaceIdiom == .pad ? 17 : 10)
        func point(_ offset: CGFloat) -> XCUICoordinate {
            area.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5 + offset / frame.height))
        }
        point(travel / 2).press(forDuration: 0.05, thenDragTo: point(-travel / 2),
                                withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.25)
    }
    #endif

    private func auditPosition(_ screen: String, location: String) throws -> Bool {
        #if os(iOS)
        waitForQuietHost("\(screen) \(location)", samples: 1, every: 0.4)
        #endif
        print("AEGIS_AUDIT_START [\(screen) \(location)]")
        var found = 0
        #if os(iOS)
        if screen == "check-strong" || screen == "dark-protection" {
            let message = app.staticTexts["markedMessage"].firstMatch
            if UIDevice.current.userInterfaceIdiom == .phone && (location == "opened" || location == "selected") {
                XCTAssertTrue(message.exists, "The message must be accessible together with the warning heading")
            }
            if message.exists {
                let frame = message.frame
                let area = try scrollArea("result")
                let view = viewport(of: area)
                print("AEGIS_PASSAGE [\(screen) \(location)] \(frame) in \(view)")
                if UIDevice.current.userInterfaceIdiom == .phone {
                    let heading = app.staticTexts["Things to notice"].firstMatch
                    let bounds = heading.exists ? heading.frame : CGRect.null
                    print("AEGIS_CUE_HEADING [\(screen) \(location)] \(bounds) in \(view)")
                    let required = location == "opened" || location == "selected"
                    let behindBar = !bounds.isEmpty && bounds.minY < view.minY - 1 &&
                        bounds.maxY > area.frame.minY + 1
                    if behindBar || (required && (bounds.isEmpty || !view.contains(bounds))) {
                        photo("audit-heading-\(screen)-\(location)")
                        XCTFail("The warning heading is missing or obscured by navigation")
                        found += 1
                    }
                }
                if frame.minY < view.minY - 1 && frame.maxY > view.minY + 1 && frame.height < view.height / 3 {
                    print("AUDIT [\(screen) \(location)] short message crosses the top of the viewport")
                    photo("audit-occluded-\(screen)-\(location)")
                    XCTFail("The navigation bar obscures part of the short message")
                    found += 1
                }
            }
        }
        #endif
        #if os(iOS)
        // XCTest can change the text size and move the ScrollView during a
        // combined request. Check the unchanged surface first on both families.
        let initial = try mobileLayout(screen)
        let surfaces = try readingSurface()
        let texts = surfaces.flatMap(\.texts)
        var reported: [PageText] = []
        found += verifyPixels(screen, location: location, surfaces: surfaces)
        let resizing: XCUIAccessibilityAuditType = [.textClipped, .dynamicType]
        let batches: [(String, XCUIAccessibilityAuditType)] = [
            ("contrast", .contrast), ("remaining", .all.subtracting(resizing.union(.contrast))),
            ("dynamicType", resizing)
        ]
        XCTAssertEqual(batches.reduce(XCUIAccessibilityAuditType()) { $0.union($1.1) }, .all)
        #else
        let batches: [(String, XCUIAccessibilityAuditType)] = [("all", .all)]
        #endif
        for (name, types) in batches {
            let started = ProcessInfo.processInfo.systemUptime
            if batches.count > 1 { print("AEGIS_AX_BEGIN [\(screen) \(location) \(name)]") }
            @MainActor func request() throws {
                try app.performAccessibilityAudit(for: types) { issue in
                    let element = issue.element.map { "\($0.elementType.rawValue) id='\($0.identifier)' label='\($0.label)' \($0.frame)" } ?? "no element"
                    let detail = "\(issue.compactDescription) | \(issue.detailedDescription) | \(element)"
                        .replacingOccurrences(of: "\n", with: " ")
                    #if os(iOS)
                    // Judge only what the screen shows. See ContrastLedger.
                    if name == "contrast", issue.auditType == .contrast, let element = issue.element {
                        let frame = element.frame, id = element.identifier, label = element.label
                        if let text = texts.first(where: {
                            $0.id == id && $0.label == label && abs($0.frame.minY - frame.minY) <= 2 &&
                                abs($0.frame.minX - frame.minX) <= 2 && abs($0.frame.height - frame.height) <= 2
                        }) {
                            reported.append(text)
                            if self.ledger.postpone(text, stop: location) {
                                self.receipt("AEGIS_HIDDEN", screen, location, text)
                                return true
                            }
                        }
                    }
                    #endif
                    print("AUDIT [\(screen) \(location)] \(detail)")
                    found += 1
                    return false
                }
            }
            do {
                #if os(iOS)
                if name != "contrast" {
                    let current = try mobileLayout(screen)
                    for (role, first) in initial {
                        guard let now = current[role], now.sameMobileStop(as: first),
                              initial.count == current.count else {
                            print("AUDIT [\(screen) \(location)] moved before \(name): \(initial) -> \(current)")
                            throw SweepError.missingArea(role)
                        }
                    }
                    if name == "dynamicType" { print("AEGIS_LAYOUT [\(screen) \(location)]") }
                }
                #endif
                // An interrupted request is never repeated. It keeps running in
                // the test service and slows everything that follows.
                try request()
                #if os(iOS)
                if name == "contrast" {
                    ledger.record(texts, reported: reported, stop: location)
                    if ledger.hidden.contains(where: { $0.stop == location }) { photo("audit-hidden-\(screen)-\(location)") }
                }
                #endif
            } catch {
                print("AUDIT [\(screen) \(location)] audit interrupted during \(name): \(error)")
                photo("audit-interrupted-\(screen)-\(location)")
                throw error
            }
            if batches.count > 1 {
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                print("AEGIS_AX_END [\(screen) \(location) \(name)] seconds=\(elapsed)")
            }
        }
        if found > 0 { photo("audit-\(screen)-\(location)") }
        return found == 0
    }

    #if os(macOS)
    func testAuditMac() throws {
        continueAfterFailure = true
        launch(["--type-probe"])
        XCTAssertTrue(app.staticTexts["probe-13-regular-ink-A"].waitForExistence(timeout: 10))
        photo("type-probe")
        try? app.performAccessibilityAudit(for: .contrast) { issue in
            print("AEGIS_PROBE \(issue.compactDescription) | \(issue.element?.identifier ?? "none")")
            return false
        }
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        launch()
        XCTAssertTrue(app.buttons["story"].waitForExistence(timeout: 10))
        try? audit("mac-home")
        tap("checkMessage"); tap("showExamples"); tap("example-m05"); tap("look")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        try? audit("mac-check")
        tap("openRecovery"); tap("mishap-paidByCard")
        XCTAssertTrue(app.buttons["step-0"].waitForExistence(timeout: 5))
        try? audit("mac-first-aid")
        goBack(); goBack(); goBack()
        tap("settings")
        XCTAssertTrue(app.buttons["Slower"].waitForExistence(timeout: 5))
        try? audit("mac-settings")
        goBack(); tap("sendMoney"); tap("begin"); waitForHelp()
        print("AEGIS_TREE " + app.debugDescription)
        try? audit("mac-guidance")
        photo("30-mac-guidance")
        tap("pay"); waitForHelp()
        try? audit("mac-list")
    }
    #endif

    private enum SweepError: Error {
        case missingArea(String), invalidViewport(CGRect), unavailableGeometry(Int)
        case stalled(String, Int, Int), missedInterval(String, Int, Int), limit(String, Int)
    }

    /// Read all roles from one immutable hierarchy. During a navigation push,
    /// the old and new pages can both be present in the first snapshot.
    private func inventory() throws -> [String] {
        var roles: [String] = []
        var nodes = [try app.snapshot()]
        while let node = nodes.popLast() {
            if node.elementType == .scrollView {
                roles.append(AuditAreas.parse(node.identifier)?.0 ?? "pending")
            }
            nodes.append(contentsOf: node.children)
        }
        return roles.sorted()
    }

    private func waitForAreas(_ screen: String) throws -> [String] {
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        var previous: [String]?
        repeat {
            let roles = try inventory()
            if AuditAreas.ready(roles, for: screen) && roles == previous { return roles }
            if roles != previous { print("AEGIS_AREAS [\(screen)] \(roles)") }
            previous = roles
            if !AuditAreas.ready(roles, for: screen) { Thread.sleep(forTimeInterval: 0.1) }
        } while ProcessInfo.processInfo.systemUptime < deadline
        throw SweepError.missingArea(screen)
    }

    private func scrollArea(_ role: String) throws -> XCUIElement {
        let matches = app.scrollViews.matching(NSPredicate(format: "identifier BEGINSWITH %@", AuditAreas.prefix(role)))
        guard matches.count == 1 else { throw SweepError.missingArea(role) }
        return matches.firstMatch
    }

    private func position(_ role: String, _ index: Int) throws -> AuditPosition {
        let id = try scrollArea(role).identifier
        guard let (found, reading) = AuditAreas.parse(id), found == role else {
            throw SweepError.unavailableGeometry(index)
        }
        print("AEGIS_MEASURE [\(index)] \(id)")
        return reading
    }

    /// Measure progress across audits too. If a Dynamic Type pass resets a
    /// scroll position, seek back through the already audited interval.
    private func audit(_ screen: String) throws {
        do {
            ledger = ContrastLedger()
            let roles = try waitForAreas(screen)
            let count = roles.count
            let opened = try roles.enumerated().map { try position($0.element, $0.offset) }
            #if os(iOS)
            for role in roles { try steady(screen, "opened", role: role) }
            #endif
            var clean = try auditPosition(screen, location: "opened")
            guard try inventory() == roles else { throw SweepError.missingArea(screen) }
            for (index, role) in roles.enumerated() {
                let view = try viewport(of: scrollArea(role))
                guard !view.isNull else { throw SweepError.invalidViewport(view) }
                var current = try position(role, index)
                var moves = 0
                // A reset can require extra gestures, never extra receipts.
                func move(down: Bool) throws {
                    guard moves < 80 else { throw SweepError.limit(screen, index) }
                    let before = current
                    for attempt in 0..<2 {
                        moves += 1
                        let area = try scrollArea(role)
                        drag(area, in: view, down: down, alternate: attempt == 1)
                        current = try position(role, index)
                        let delta = down ? current.y - before.y : before.y - current.y
                        if delta > AuditPosition.tolerance { return }
                    }
                    throw SweepError.stalled(screen, index, before.y)
                }
                while !current.atTop { try move(down: false) }
                if !opened[index].atTop {
                    let passed = try auditPosition(screen, location: "\(index)-top")
                    clean = clean && passed
                }
                let initialEnd = current.end
                var last = current
                var positions = 1
                print("AEGIS_OFFSET [\(screen) \(index)] \(last.y)/\(last.end) height=\(Int(view.height.rounded(.up)))")
                while !last.atBottom {
                    guard positions < 40 else { throw SweepError.limit(screen, index) }
                    current = try position(role, index)
                    moves = 0
                    #if os(iOS)
                    // Leave only with a reading that needs no further move.
                    seeking: while true {
                        let next = AuditGeometry.seek(from: current, after: last, height: view.height)
                        guard moves < 60 else { throw SweepError.stalled(screen, index, current.y) }
                        moves += 1
                        let area = try scrollArea(role)
                        switch next {
                        case .arrived:
                            if current.atBottom { break seeking }
                            guard let surface = try readingSurface().first(where: { $0.role == role }),
                                  let shift = AuditGeometry.place(surface.frames, whole: surface.whole, top: surface.view.minY,
                                                                  height: windowFrame.height, at: current.y,
                                                                  allowed: AuditGeometry.window(after: last, height: view.height))
                            else { break seeking }
                            nudge(area, by: shift)
                        case .flick(let down): drag(area, in: view, down: down, alternate: moves % 2 == 0, fast: true)
                        case .drag(let shift): nudge(area, by: shift)
                        }
                        current = try position(role, index)
                    }
                    #else
                    while current.y <= last.y + AuditPosition.tolerance, !current.atBottom {
                        try move(down: true)
                    }
                    #endif
                    guard abs(initialEnd - current.end) <= AuditPosition.tolerance,
                          current.advances(from: last, visibleHeight: view.height) else {
                        throw SweepError.missedInterval(screen, last.y, current.y)
                    }
                    print("AEGIS_OFFSET [\(screen) \(index)] \(current.y)/\(current.end) height=\(Int(view.height.rounded(.up)))")
                    #if os(iOS)
                    if current.atBottom { try steady(screen, "\(index)-\(positions)", role: role) }
                    #endif
                    let passed = try auditPosition(screen, location: "\(index)-\(positions)")
                    clean = clean && passed
                    last = current
                    positions += 1
                }
                print("AUDITED [\(screen)] area \(index + 1): \(positions) positions")
            }
            guard try inventory() == roles else { throw SweepError.missingArea(screen) }
            #if os(iOS)
            let shown = try showHidden(screen)
            clean = clean && shown
            #endif
            if clean { print("AEGIS_AUDIT_OK [\(screen)] areas=\(count)") }
        } catch {
            print("AUDIT [\(screen)] incomplete scroll coverage: \(error)")
            photo("audit-incomplete-\(screen)")
            throw error
        }
    }

    private func drag(_ area: XCUIElement, in view: CGRect, down: Bool, alternate: Bool = false,
                      afterTyping: Bool = false, fast: Bool = false) {
        #if os(macOS)
        let amount = min(180, view.height * 0.45)
        area.scroll(byDeltaX: 0, deltaY: down ? -amount : amount)
        #else
        let frame = area.frame
        let typing = afterTyping && UIDevice.current.userInterfaceIdiom == .phone
        let startX = AuditGeometry.dragX(in: view, typingOnPhone: typing, alternate: alternate)
        func point(_ pageY: CGFloat) -> XCUICoordinate {
            let x = (startX - frame.minX) / frame.width
            return area.coordinate(withNormalizedOffset: CGVector(dx: x, dy: (pageY - frame.minY) / frame.height))
        }
        // The distance comes from the visible area, so landscape and split
        // windows overlap like a portrait page. A slow drag adds no momentum.
        let path = AuditGeometry.dragPath(in: view)
        let low = point(path.low), high = point(path.high)
        if typing { print("AEGIS_TYPING_DRAG viewport=\(view) x=\(startX)") }
        (down ? low : high).press(forDuration: 0.05, thenDragTo: down ? high : low,
                                  withVelocity: fast ? .fast : .slow, thenHoldForDuration: fast ? 0 : 0.4)
        #endif
        Thread.sleep(forTimeInterval: 0.25)
    }

    #if os(iOS)
    /// Use the same timing choices available to a learner. A slow test host
    /// must fail if the demonstration starts during the unaided inspection.
    func testAuditLauncherBeforeHelp() throws {
        launch()
        tap("settings"); tap("Longer"); tap("Let me try first"); goBack()
        tap("sendMoney"); tap("begin")
        let leave = app.buttons["leave"].firstMatch
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        XCTAssertTrue(leave.isHittable)
        let initial = leave.frame
        XCTAssertEqual(text("assistanceStatus"), "I will show you, if you pause")
        XCTAssertFalse(app.descendants(matching: .any)["hint"].firstMatch.exists)
        try audit("launcher")
        XCTAssertFalse(app.descendants(matching: .any)["hint"].firstMatch.exists, "Help arrived during the unaided sweep")
        tap("help"); tap("help"); tap("help"); waitForHelp()
        XCTAssertEqual(text("assistanceStatus"), "Follow the pointer")
        XCTAssertTrue(leave.isHittable)
        XCTAssertEqual(leave.frame.midY, initial.midY, accuracy: 2, "Stop moved as help arrived")
        tap("leave")
        XCTAssertEqual(text("headline"), "Stopping is fine. It will be here when you want it.")
    }

    /// The plain Back button and the edge swipe must both return to Home.
    func testBackButtonAndSwipe() {
        launch()
        tap("settings")
        let back = app.navigationBars.buttons["back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        XCTAssertEqual(back.label, "Back")
        XCTAssertGreaterThanOrEqual(back.frame.width, 43.5)
        back.tap()
        XCTAssertTrue(app.buttons["checkMessage"].waitForExistence(timeout: 10))
        tap("progress")
        XCTAssertTrue(app.buttons["explain"].waitForExistence(timeout: 10))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(app.buttons["checkMessage"].waitForExistence(timeout: 10), "The edge swipe did not go back")
        XCTAssertTrue(app.buttons["explain"].waitForNonExistence(timeout: 10))
        // A swipe on Home has nowhere to go and must not block the next page.
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        tap("settings")
        XCTAssertTrue(app.buttons["Slower"].waitForExistence(timeout: 10))
    }

    func testAuditRehearsal() throws {
        continueAfterFailure = true
        launch()
        XCTAssertTrue(app.buttons["checkMessage"].waitForExistence(timeout: 15))
        XCUIDevice.shared.appearance = .light
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts["lightHome"].waitForExistence(timeout: 10))
        XCTAssertLessThan(app.frame.width, app.frame.height, "expected portrait")
        try audit("home")
        tap("sendMoney"); try audit("introduction")
        tap("begin"); waitForHelp()
        XCTAssertEqual(text("assistanceStatus"), "Follow the pointer")
        try audit("launcher-demonstrated")
        tap("pay"); waitForHelp(); try audit("list")
        tap("patel"); waitForHelp(); try audit("keypad")
        tap("key2"); tap("key5"); tap("next"); waitForHelp(); try audit("review")
        tap("right"); waitForHelp(); try audit("confirmation")
        tap("send"); try audit("summary")
        tap("done"); tap("progress"); try audit("independence")
        tap("explain"); try audit("independence-explained")
    }

    func testAuditStoryAndMessages() throws {
        continueAfterFailure = true
        launch()
        tap("story"); try audit("story-message")
        tap("storyLook"); try audit("story-cues")
        tap("tryFirst"); tap("own"); tap("parcel"); tap("none"); try audit("story-between")
        tap("skip"); try audit("story-finale")
        tap("finishStory")
        tap("checkMessage"); try audit("message-check")
        goBack()
        tap("drill"); try audit("drill")
        tap("drillCheck"); try audit("drill-feedback")
        goBack()
        tap("settings"); try audit("settings")
    }

    func testAuditRecoveryAndStopping() throws {
        continueAfterFailure = true
        launch()
        tap("story"); tap("storyLook"); tap("showFirst"); waitForHelp()
        tap("link")
        XCTAssertTrue(text("note").contains("sender"))
        try audit("story-correction")
        tap("help"); waitForHelp()
        XCTAssertEqual(text("assistanceStatus"), "Follow the pointer")
        try audit("story-help-repeated")
        tap("leave"); tap("finishStory")
        tap("videoCall"); tap("begin"); waitForHelp(); tap("leave")
        XCTAssertTrue(text("headline").contains("Stopping"))
        try audit("stopped")
        photo("31-stopped")
    }

    func testAuditProtection() throws {
        continueAfterFailure = true
        launch()
        XCTAssertTrue(app.staticTexts["lightHome"].waitForExistence(timeout: 10))
        tap("checkMessage"); tap("showExamples"); try audit("example-options")
        tap("showExamples"); tap("messageText")
        app.typeText("Hi, this is the fraud team at your bank. Reply with the 6-digit code at paypa1.com/verify now and don't tell anyone.")
        tap("look", afterTyping: true)
        XCTAssertTrue(text("concernTitle").contains("Stop and check first"), text("concernTitle"))
        let message = app.staticTexts["markedMessage"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertTrue(text("markedMessage").contains("Reply with the 6-digit code"))
        XCTAssertFalse(app.links["markedMessage"].exists)
        try photo("41-unselected-message", showing: "markedMessage")
        try audit("check-strong")
        tap("cue-credentials")
        XCTAssertTrue(app.buttons["cue-credentials"].isSelected)
        try photo("40-marked-message", showing: "markedMessage")
        let area = app.scrollViews.containing(.any, identifier: "markedMessage").firstMatch
        XCTAssertTrue(viewport(of: area).contains(message.frame), "The entire selected passage must be visible")
        XCTAssertTrue((app.staticTexts["markedMessage"].firstMatch.value as? String)?.contains("Selected sign") == true)
        XCTAssertTrue(try auditHere("check-strong", "selected", role: "result"))
        tap("openRecovery")
        XCTAssertTrue(app.buttons["mishap-stillTalking"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["openRecovery"].waitForNonExistence(timeout: 10))
        try audit("recovery")
        tap("mishap-stillTalking")
        XCTAssertTrue(app.buttons["step-0"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["mishap-stillTalking"].waitForNonExistence(timeout: 10))
        try audit("recovery-steps")
        goBack(); goBack(); goBack()
        tap("trusted"); try audit("trusted-empty")
        tap("trustedName"); app.typeText("Maria")
        tap("trustedPhone", afterTyping: true); app.typeText("5550100")
        tap("saveTrusted", afterTyping: true); try audit("trusted-saved")
        tap("reviewText0"); try audit("trusted-text-review")
        tap("cancelTrusted")
        goBack(); try audit("home-with-trusted")
        tap("protectionSetup"); try audit("protection")
        let setting = app.buttons["setting-unknownSenders"].firstMatch
        XCTAssertFalse(setting.isSelected)
        tap("setting-unknownSenders")
        XCTAssertTrue(setting.isSelected)
        try photo("43-reviewed-guide", showing: "setting-unknownSenders")
        XCTAssertTrue(try auditHere("protection", "reviewed", role: "protection"))
        tap("setting-unknownSenders")
        XCTAssertFalse(setting.isSelected)
    }

    func testAuditMessageResultsAndEmptyProgress() throws {
        continueAfterFailure = true
        launch()
        tap("progress")
        XCTAssertTrue(text("emptyProgress").contains("separate"))
        try audit("empty-progress")
        goBack(); tap("checkMessage"); tap("look")
        XCTAssertTrue(text("messageProblem").contains("first"))
        try audit("missing-message")
        tap("messageText"); app.typeText("See you on Sunday.")
        tap("look", afterTyping: true)
        XCTAssertTrue(text("noCues").contains("does not prove"))
        try audit("no-cues")
        photo("32-no-cues")
        tap("clearMessage")
        XCTAssertFalse(app.descendants(matching: .any)["noCues"].firstMatch.exists)
        tap("messageText"); app.typeText("Final notice. Pay the $2 customs fee.")
        tap("look", afterTyping: true)
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
        try audit("message-cues")
        tap("practiceMessage")
        XCTAssertTrue(app.buttons["begin"].waitForExistence(timeout: 5))
    }

    /// Every step of every other rehearsal, with its demonstration. Each line
    /// lists the right controls in order; "/" separates taps within one step.
    func testAuditOtherRehearsals() throws {
        continueAfterFailure = true
        launch()
        for (scenario, steps) in [
            ("deliveryMessage", ["part1", "own", "parcel", "gloves", "none"]),
            ("videoCall", ["video", "rosa", "mic", "camera", "end"]),
            ("payBill", ["bills", "water", "key4/key8/next", "right", "pay"]),
            ("unfamiliarScreen", ["asks", "later", "settings"]),
        ] {
            tap(scenario); tap("begin")
            for (i, step) in steps.enumerated() {
                waitForHelp()
                try audit("\(scenario)-\(i + 1)")
                for id in step.split(separator: "/") { tap(String(id)) }
            }
            XCTAssertEqual(text("headline"), "You finished. Next time, help will wait a little longer.")
            tap("done")
        }
    }

    func testLargestTextStillWorks() throws {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.staticTexts["largestHome"].waitForExistence(timeout: 10), "SwiftUI did not receive AX5")
        photo("20-largest-home")
        try audit("largest-home")
        tap("checkMessage"); tap("showExamples"); tap("example-m05"); tap("look")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        try photo("38-largest-protection", showing: "concernTitle")
        try audit("largest-protection")
        goBack()
        tap("protectionSetup")
        // At AX5 the guide can be many viewports tall. Exercise the first
        // control on the way in, then sweep the entire restored guide.
        XCTAssertTrue(app.buttons["setting-unknownSenders"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["setting-unknownSenders"].isSelected)
        tap("setting-unknownSenders")
        XCTAssertTrue(app.buttons["setting-unknownSenders"].isSelected)
        try photo("44-largest-guide", showing: "setting-unknownSenders")
        tap("setting-unknownSenders")
        XCTAssertFalse(app.buttons["setting-unknownSenders"].isSelected)
        try audit("largest-guide")
        goBack()
        tap("sendMoney"); tap("begin"); waitForHelp(); photo("21-largest-phone")
        tap("pay"); waitForHelp(); photo("22-largest-list"); tap("patel"); waitForHelp(); photo("23-largest-keypad")
        try audit("largest-keypad")
        tap("key2"); tap("key5"); tap("next"); waitForHelp(); tap("right"); waitForHelp(); tap("send")
        XCTAssertEqual(text("headline"), "You finished. Next time, help will wait a little longer.")
    }

    func testDarkAppearance() throws {
        // The native runner has configured this simulator before launching
        // XCTest. Also support direct execution of this method from Xcode.
        let previous = XCUIDevice.shared.appearance
        defer {
            if previous != .dark { XCUIDevice.shared.appearance = previous }
        }
        if previous != .dark { XCUIDevice.shared.appearance = .dark }
        launch()
        XCTAssertTrue(app.buttons["checkMessage"].waitForExistence(timeout: 15))
        print("AEGIS_APPEARANCE_DEVICE before=\(previous) active=\(XCUIDevice.shared.appearance)")
        XCTAssertEqual(XCUIDevice.shared.appearance, .dark, "Device appearance did not change")
        guard app.staticTexts["darkHome"].waitForExistence(timeout: 15) else {
            photo("audit-missing-dark-home")
            XCTFail("The active window did not receive dark appearance")
            return
        }
        photo("24-dark-home")
        tap("checkMessage"); tap("showExamples"); tap("example-m02"); tap("look")
        try photo("39-dark-protection", showing: "concernTitle")
        try audit("dark-protection")
        tap("cue-link")
        XCTAssertTrue(app.buttons["cue-link"].isSelected)
        try photo("42-dark-marked", showing: "markedMessage")
        let darkMessage = app.staticTexts["markedMessage"].firstMatch
        let darkArea = try scrollArea("result")
        XCTAssertTrue(viewport(of: darkArea).contains(darkMessage.frame))
        XCTAssertTrue((darkMessage.value as? String)?.contains("Selected sign") == true)
        XCTAssertTrue(try auditHere("dark-protection", "selected", role: "result"))
        goBack()
        tap("deliveryMessage"); tap("begin"); waitForHelp(); photo("25-dark-message")
        try audit("dark-message")
    }

    func testLandscape() throws {
        launch()
        XCTAssertTrue(app.buttons["checkMessage"].waitForExistence(timeout: 15))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "expected landscape before first aid")
        tap("recovery"); tap("mishap-sharedCode")
        guard app.descendants(matching: .any)["recoveryProgress"].firstMatch.waitForExistence(timeout: 10),
              app.buttons["step-0"].exists else {
            photo("audit-missing-landscape-steps")
            XCTFail("Expected the recovery instructions after selecting shared code")
            return
        }
        try audit("landscape-first-aid")
        goBack(); goBack()
        tap("payBill"); tap("begin"); waitForHelp(); photo("26-landscape")
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "expected landscape")
        try audit("landscape-bill")
        tap("bills")
    }
    #endif
}
