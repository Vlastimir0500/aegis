import XCTest

/// Drives the real app. Each test attaches screenshots as evidence.
@MainActor
final class AEGISUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let e = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 10), "missing \(id)", file: file, line: line)
        #if os(macOS)
        for _ in 0..<12 where !e.isHittable { app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -160) }
        e.click()
        #else
        for _ in 0..<6 where !e.isHittable { app.swipeUp() }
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
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func text(_ id: String) -> String {
        let e = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 10), "missing \(id)")
        return e.label
    }

    /// The defining moment, end to end, by tapping like a person.
    func testStoryEndsWithoutHelpForSomeoneWhoManagesAlone() {
        launch()
        photo("01-home")
        tap("story"); photo("02-story-message")
        tap("storyLook"); photo("03-story-cues")
        tap("tryFirst")
        for run in 1...4 {
            photo("04-phone-\(run)")
            tap("own"); tap("parcel"); tap("none")
            if run < 4 { photo("05-between-\(run)"); tap("nextPhone") }
        }
        XCTAssertTrue(text("finale").contains("needed nothing"), text("finale"))
        photo("06-finale")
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

    func testMessageCheckNeverGivesAVerdict() {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("Final notice. Pay the $2 customs fee at larkpost-fees.example")
        tap("look")
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
        photo("17-message-cues")
    }

    func testDrill() {
        launch()
        tap("drill")
        for i in 0..<8 { if i == 0 { photo("18-drill") }; tap("drillCheck"); if i == 0 { photo("19-drill-feedback") }; tap("drillNext") }
    }

    #if os(iOS)
    /// Apple's automated audit of everything it can check: contrast, hit
    /// regions, clipped text, Dynamic Type, labels, and traits. It runs where
    /// the screen opens and again after every half screen of scrolling, to the
    /// end of every scrolling area.
    ///
    /// Half of a word cut off by an edge cannot be judged. A finding on an
    /// element that is partly or fully scrolled out of view therefore counts
    /// only against a stop where the whole element was in view and audited.
    /// If there was no such stop, or the audit cannot name the element, the
    /// finding fails the test. Nothing else is excused.
    private func audit(_ screen: String) throws {
        // Judge the screen at rest, not halfway through a transition.
        Thread.sleep(forTimeInterval: 1.5)
        var seenWhole: Set<String> = []
        var deferred: [String: String] = [:]
        try audit(screen, stop: 0, in: nil, seenWhole: &seenWhole, deferred: &deferred)
        for index in 0..<app.scrollViews.count {
            let area = app.scrollViews.element(boundBy: index)
            var stops = 0
            while stops < 20, try scroll(area, down: true) {
                stops += 1
                try audit(screen, stop: stops, in: area, seenWhole: &seenWhole, deferred: &deferred)
            }
            XCTAssertLessThan(stops, 20, "never reached the end of \(screen)")
            for _ in 0..<stops { _ = try scroll(area, down: false) }
            print("AUDITED [\(screen)] area \(index + 1): \(stops + 1) positions")
        }
        for (element, finding) in deferred where !seenWhole.contains(element) {
            XCTFail("[\(screen)] \(finding), and it was never fully in view")
        }
    }

    private func audit(_ screen: String, stop: Int, in area: XCUIElement?, seenWhole: inout Set<String>, deferred: inout [String: String]) throws {
        // Everything inside a scrolling area, and whether all of it is in view.
        // Elements are told apart by label and by position in the content, so
        // that one of several equal labels cannot stand in for another.
        var whole: Set<String> = []
        var cut: [String: String] = [:]
        for index in 0..<app.scrollViews.count {
            let scrollView = app.scrollViews.element(boundBy: index)
            let view = visiblePart(of: scrollView)
            let tree = try scrollView.snapshot()
            let contentTop = tree.children.first { !$0.label.contains("scroll bar") }?.frame.minY ?? 0
            for e in descendants(of: tree) where !e.label.isEmpty {
                let identity = "area \(index) " + place(e.label, e.frame.offsetBy(dx: 0, dy: -contentTop))
                if view.insetBy(dx: -1, dy: -1).contains(e.frame) { whole.insert(identity) } else { cut[place(e.label, e.frame)] = identity }
            }
        }
        var found = 0
        var postponed: [String: String] = [:]
        try app.performAccessibilityAudit { issue in
            let text = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "no element"
            let finding = "\(issue.compactDescription) | \(issue.detailedDescription) | \(text)".replacingOccurrences(of: "\n", with: " ")
            if let e = issue.element, let identity = cut[self.place(e.label, e.frame)] {
                postponed[identity] = finding
                print("AUDIT-CUT-OFF [\(screen) stop \(stop)] \(finding)")
                return true
            }
            found += 1
            print("AUDIT [\(screen) stop \(stop)] \(finding)")
            return false
        }
        seenWhole.formUnion(whole)
        deferred.merge(postponed) { old, _ in old }
        if found > 0 { photo("audit-\(screen)-\(stop)") }
    }

    private func place(_ label: String, _ f: CGRect) -> String { "\(label)|\(Int(f.minX.rounded()))|\(Int(f.minY.rounded()))" }

    private func descendants(of e: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
        e.children.flatMap { [$0] + descendants(of: $0) }
    }

    private func visiblePart(of area: XCUIElement) -> CGRect {
        let bar = app.navigationBars.firstMatch
        let top = max(area.frame.minY, bar.exists ? bar.frame.maxY : 0)
        let bottom = min(area.frame.maxY, app.frame.maxY)
        return CGRect(x: area.frame.minX, y: top, width: area.frame.width, height: max(0, bottom - top))
    }

    /// Drags by half the visible height without a fling. Returns whether anything moved.
    private func scroll(_ area: XCUIElement, down: Bool) throws -> Bool {
        let view = visiblePart(of: area)
        guard view.height > 80 else { return false }
        func layout() throws -> [String] { try descendants(of: area.snapshot()).filter { !$0.label.isEmpty && !$0.label.contains("scroll bar") }.map { place($0.label, $0.frame) } }
        let before = try layout()
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let low = origin.withOffset(CGVector(dx: view.midX - app.frame.minX, dy: view.minY + view.height * 0.8 - app.frame.minY))
        let high = origin.withOffset(CGVector(dx: view.midX - app.frame.minX, dy: view.minY + view.height * 0.3 - app.frame.minY))
        (down ? low : high).press(forDuration: 0.05, thenDragTo: down ? high : low, withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.8)
        return try layout() != before
    }

    func testAuditRehearsal() throws {
        continueAfterFailure = true
        launch()
        try audit("home")
        tap("sendMoney"); try audit("introduction")
        tap("begin"); try audit("launcher")
        waitForHelp(); try audit("launcher-demonstrated")
        tap("pay"); waitForHelp(); try audit("list")
        tap("patel"); waitForHelp(); try audit("keypad")
        tap("key2"); tap("key5"); tap("next"); waitForHelp(); try audit("review")
        tap("right"); waitForHelp(); tap("send"); try audit("summary")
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

    func testLargestTextStillWorks() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        photo("20-largest-home")
        tap("sendMoney"); tap("begin"); waitForHelp(); photo("21-largest-phone")
        tap("pay"); waitForHelp(); photo("22-largest-list"); tap("patel"); waitForHelp(); photo("23-largest-keypad")
        tap("key2"); tap("key5"); tap("next"); waitForHelp(); tap("right"); waitForHelp(); tap("send")
        XCTAssertEqual(text("headline"), "You finished. Next time, help will wait a little longer.")
    }

    func testDarkAppearance() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch()
        photo("24-dark-home")
        tap("deliveryMessage"); tap("begin"); photo("25-dark-message")
    }

    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch()
        tap("payBill"); tap("begin"); photo("26-landscape")
        tap("bills")
    }
    #endif
}
