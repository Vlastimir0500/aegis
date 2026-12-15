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
        guard e.exists || e.waitForExistence(timeout: 10) else {
            XCTFail("missing \(id)", file: file, line: line)
            return
        }
        // A target may be above the viewport after a correction or below it
        // after help arrives. Move the column that actually owns this target.
        if !e.isHittable {
            let owner = app.scrollViews.containing(.any, identifier: id).firstMatch
            let area = owner.exists ? owner : app.scrollViews.firstMatch
            for _ in 0..<20 {
                if e.isHittable || !area.exists { break }
                let above = !e.frame.isEmpty && e.frame.midY < area.frame.midY
                #if os(macOS)
                area.scroll(byDeltaX: 0, deltaY: above ? 160 : -160)
                #else
                if above { area.swipeDown(velocity: .slow) } else { area.swipeUp(velocity: .slow) }
                #endif
            }
        }
        guard e.isEnabled, e.isHittable else {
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
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func text(_ id: String) -> String {
        let e = app.descendants(matching: .any)[id].firstMatch
        guard e.waitForExistence(timeout: 10) else {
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
        tap("look")
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
        photo("17-message-cues")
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
    func testProtectionFromCheckToSomeoneToAsk() {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("USPS: your parcel is on hold. Pay the $1.99 fee at usps-redelivery.com/pay within 24 hours.")
        tap("look")
        XCTAssertTrue(text("concernTitle").contains("Stop and check first"), text("concernTitle"))
        XCTAssertTrue(text("linkDestination").contains("usps-redelivery.com"), text("linkDestination"))
        XCTAssertFalse(app.links["linkDestination"].exists)
        XCTAssertFalse(app.links["markedMessage"].exists)
        photo("33-check-link")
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
        tap("trustedPhone"); app.typeText("5550100")
        tap("saveTrusted")
        XCTAssertTrue(app.descendants(matching: .any)["trustedPerson0"].firstMatch.waitForExistence(timeout: 5), "person not saved")
        photo("36-someone-to-ask")
        goBack()
        XCTAssertTrue(app.descendants(matching: .any)["homeCallTrusted"].firstMatch.waitForExistence(timeout: 5), "home should offer the call")
        tap("protectionSetup")
        tap("setting-unknownSenders")
        photo("37-iphone-protection")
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

    private func auditPosition(_ screen: String, location: String) throws {
        var found = 0
        try app.performAccessibilityAudit { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) id='\($0.identifier)' label='\($0.label)' \($0.frame)" } ?? "no element"
            let detail = "\(issue.compactDescription) | \(issue.detailedDescription) | \(element)"
                .replacingOccurrences(of: "\n", with: " ")
            print("AUDIT [\(screen) \(location)] \(detail)")
            found += 1
            return false
        }
        if found > 0 { photo("audit-\(screen)-\(location)") }
        else if location == "opened" { print("AEGIS_AUDIT_OK [\(screen)]") }
    }

    #if os(macOS)
    func testAuditMac() throws {
        continueAfterFailure = true
        launch()
        XCTAssertTrue(app.buttons["story"].waitForExistence(timeout: 10))
        try auditPosition("mac-home", location: "opened")
        tap("checkMessage"); tap("showExamples"); tap("example-m05"); tap("look")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        try auditPosition("mac-check", location: "opened")
        tap("openRecovery"); tap("mishap-paidByCard")
        try auditPosition("mac-first-aid", location: "opened")
        goBack(); goBack(); goBack()
        tap("settings")
        XCTAssertTrue(app.buttons["Slower"].waitForExistence(timeout: 5))
        try auditPosition("mac-settings", location: "opened")
        goBack(); tap("sendMoney"); tap("begin"); waitForHelp()
        try auditPosition("mac-guidance", location: "opened")
        photo("30-mac-guidance")
        tap("pay"); waitForHelp()
        try auditPosition("mac-list", location: "opened")
    }
    #endif

    #if os(iOS)
    /// Audit the opening viewport and every half-screen of every scrolling
    /// area. Help may have scrolled an area already, so first seek its top.
    /// No issue is excused, including one near a viewport edge.
    private func audit(_ screen: String) throws {
        Thread.sleep(forTimeInterval: 1.5)
        try auditPosition(screen, location: "opened")
        for index in 0..<app.scrollViews.count {
            let area = app.scrollViews.element(boundBy: index)
            let limit = 40
            var rewound = 0
            while rewound < limit, try scroll(area, down: false) { rewound += 1 }
            XCTAssertLessThan(rewound, limit, "never reached the top of \(screen)")
            if rewound > 0 { try auditPosition(screen, location: "\(index)-top") }
            var stops = 0
            while stops < limit, try scroll(area, down: true) {
                stops += 1
                try auditPosition(screen, location: "\(index)-\(stops)")
            }
            XCTAssertLessThan(stops, limit, "never reached the end of \(screen)")
            print("AUDITED [\(screen)] area \(index + 1): \(stops + 1) positions")
        }
    }

    private func descendants(of e: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
        e.children.flatMap { [$0] + descendants(of: $0) }
    }

    private struct Landmark {
        let key: String
        let y: CGFloat
    }

    /// Compare the resting positions of content, independent of AX tree order,
    /// transient scroll indicators, focus rings and animated decorations.
    private func landmarks(in area: XCUIElement, viewport: CGRect) throws -> [Landmark] {
        let visible = try descendants(of: area.snapshot()).filter {
            !$0.frame.isEmpty && $0.frame.intersects(viewport)
        }
        let content = visible.filter {
            switch $0.elementType {
            case .button, .staticText, .textField, .textView, .link, .switch, .secureTextField: true
            default: false
            }
        }
        let anchors = content.isEmpty ? visible.filter {
            $0.elementType != .scrollBar && !$0.label.isEmpty &&
                !$0.label.localizedCaseInsensitiveContains("scroll bar")
        } : content
        return anchors.map {
            Landmark(key: "\($0.elementType.rawValue)|\($0.identifier.isEmpty ? $0.label : $0.identifier)", y: $0.frame.minY)
        }.sorted { $0.key == $1.key ? $0.y < $1.y : $0.key < $1.key }
    }

    /// Drag by half the viewport and pause before releasing, so adjacent
    /// audited positions overlap even on long pages at accessibility sizes.
    private func scroll(_ area: XCUIElement, down: Bool) throws -> Bool {
        let frame = area.frame
        let bar = app.navigationBars.firstMatch
        var view = frame.intersection(app.frame)
        if bar.exists {
            let top = max(view.minY, bar.frame.maxY)
            view = CGRect(x: view.minX, y: top, width: view.width, height: max(0, view.maxY - top))
        }
        guard view.height > 80, view.width > 0 else {
            XCTFail("Cannot inspect scroll area with visible bounds \(view)")
            return false
        }
        let before = try landmarks(in: area, viewport: view)
        func point(_ fraction: CGFloat) -> XCUICoordinate {
            let x = (view.midX - frame.minX) / frame.width
            let y = (view.minY + view.height * fraction - frame.minY) / frame.height
            return area.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        let low = point(0.8), high = point(0.3)
        (down ? low : high).press(forDuration: 0.05, thenDragTo: down ? high : low,
                                  withVelocity: .default, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.8)
        let after = try landmarks(in: area, viewport: view)
        guard !before.isEmpty, !after.isEmpty else {
            XCTFail("Cannot observe accessible scroll content in \(view)")
            return false
        }
        return before.count != after.count || zip(before, after).contains { pair in
            pair.0.key != pair.1.key || abs(pair.0.y - pair.1.y) > 2
        }
    }

    func testAuditRehearsal() throws {
        continueAfterFailure = true
        XCUIDevice.shared.appearance = .light
        XCUIDevice.shared.orientation = .portrait
        launch()
        XCTAssertTrue(app.staticTexts["lightHome"].waitForExistence(timeout: 10))
        XCTAssertLessThan(app.frame.width, app.frame.height, "expected portrait")
        try audit("home")
        tap("sendMoney"); try audit("introduction")
        tap("begin"); try audit("launcher")
        waitForHelp(); try audit("launcher-demonstrated")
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
        tap("checkMessage"); tap("showExamples"); try audit("example-options")
        tap("showExamples"); tap("messageText")
        app.typeText("Hi, this is the fraud team at your bank. Reply with the 6-digit code at paypa1.com/verify now and don't tell anyone.")
        tap("look")
        XCTAssertTrue(text("concernTitle").contains("Stop and check first"), text("concernTitle"))
        try audit("check-strong")
        tap("openRecovery"); try audit("recovery")
        tap("mishap-stillTalking"); try audit("recovery-steps")
        goBack(); goBack(); goBack()
        tap("trusted"); try audit("trusted-empty")
        tap("trustedName"); app.typeText("Maria")
        tap("trustedPhone"); app.typeText("5550100")
        tap("saveTrusted"); try audit("trusted-saved")
        tap("reviewText0"); try audit("trusted-text-review")
        tap("cancelTrusted")
        goBack(); try audit("home-with-trusted")
        tap("protectionSetup"); try audit("protection")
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
        tap("look")
        XCTAssertTrue(text("noCues").contains("does not prove"))
        try audit("no-cues")
        photo("32-no-cues")
        tap("clearMessage")
        XCTAssertFalse(app.descendants(matching: .any)["noCues"].firstMatch.exists)
        tap("messageText"); app.typeText("Final notice. Pay the $2 customs fee.")
        tap("look")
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
        try audit("largest-protection")
        photo("38-largest-protection")
        goBack()
        tap("sendMoney"); tap("begin"); waitForHelp(); photo("21-largest-phone")
        tap("pay"); waitForHelp(); photo("22-largest-list"); tap("patel"); waitForHelp(); photo("23-largest-keypad")
        try audit("largest-keypad")
        tap("key2"); tap("key5"); tap("next"); waitForHelp(); tap("right"); waitForHelp(); tap("send")
        XCTAssertEqual(text("headline"), "You finished. Next time, help will wait a little longer.")
    }

    func testDarkAppearance() throws {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch()
        XCTAssertTrue(app.staticTexts["darkHome"].waitForExistence(timeout: 10))
        photo("24-dark-home")
        tap("checkMessage"); tap("showExamples"); tap("example-m02"); tap("look")
        try audit("dark-protection")
        photo("39-dark-protection")
        goBack()
        tap("deliveryMessage"); tap("begin"); waitForHelp(); photo("25-dark-message")
        try audit("dark-message")
    }

    func testLandscape() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch()
        tap("recovery"); tap("mishap-sharedCode")
        try audit("landscape-first-aid")
        goBack(); goBack()
        tap("payBill"); tap("begin"); waitForHelp(); photo("26-landscape")
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "expected landscape")
        try audit("landscape-bill")
        tap("bills")
    }
    #endif
}
