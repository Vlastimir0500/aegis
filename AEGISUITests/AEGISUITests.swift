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

    private func viewport(of area: XCUIElement) -> CGRect {
        var view = area.frame.intersection(app.frame)
        #if os(iOS)
        let bar = app.navigationBars.firstMatch
        if bar.exists, bar.frame.intersects(view) {
            let top = max(view.minY, bar.frame.maxY)
            view = CGRect(x: view.minX, y: top, width: view.width, height: max(0, view.maxY - top))
        }
        #endif
        return view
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
            if !frame.isEmpty, view.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                photo(name)
                return
            }
            guard attempt < 40, try scroll(area, down: frame.midY > view.midY) else { break }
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
    func testProtectionFromCheckToSomeoneToAsk() throws {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("USPS: your parcel is on hold. Pay the $1.99 fee at usps-redelivery.com/pay within 24 hours.")
        tap("look")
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

    private func auditPosition(_ screen: String, location: String) throws -> Bool {
        print("AEGIS_AUDIT_START [\(screen) \(location)]")
        var found = 0
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element.map { "\($0.elementType.rawValue) id='\($0.identifier)' label='\($0.label)' \($0.frame)" } ?? "no element"
                let detail = "\(issue.compactDescription) | \(issue.detailedDescription) | \(element)"
                    .replacingOccurrences(of: "\n", with: " ")
                print("AUDIT [\(screen) \(location)] \(detail)")
                found += 1
                return false
            }
        } catch {
            print("AUDIT [\(screen) \(location)] audit interrupted: \(error)")
            photo("audit-interrupted-\(screen)-\(location)")
            throw error
        }
        if found > 0 { photo("audit-\(screen)-\(location)") }
        return found == 0
    }

    #if os(macOS)
    func testAuditMac() throws {
        continueAfterFailure = true
        launch()
        XCTAssertTrue(app.buttons["story"].waitForExistence(timeout: 10))
        try audit("mac-home")
        tap("checkMessage"); tap("showExamples"); tap("example-m05"); tap("look")
        XCTAssertTrue(app.descendants(matching: .any)["concernTitle"].firstMatch.waitForExistence(timeout: 5))
        try audit("mac-check")
        tap("openRecovery"); tap("mishap-paidByCard")
        XCTAssertTrue(app.buttons["step-0"].waitForExistence(timeout: 5))
        try audit("mac-first-aid")
        goBack(); goBack(); goBack()
        tap("settings")
        XCTAssertTrue(app.buttons["Slower"].waitForExistence(timeout: 5))
        try audit("mac-settings")
        goBack(); tap("sendMoney"); tap("begin"); waitForHelp()
        try audit("mac-guidance")
        photo("30-mac-guidance")
        tap("pay"); waitForHelp()
        try audit("mac-list")
    }
    #endif

    private enum SweepError: Error {
        case missingArea(String), invalidViewport(CGRect), missingContent(CGRect), limit(String, Int)
    }

    /// Only issue a receipt after every region reached both ends and every
    /// sampled position passed. Continue collecting issues after a finding.
    private func audit(_ screen: String) throws {
        Thread.sleep(forTimeInterval: 1.5)
        var clean = try auditPosition(screen, location: "opened")
        let count = app.scrollViews.count
        do {
            guard count > 0 else { throw SweepError.missingArea(screen) }
            for index in 0..<count {
                let area = app.scrollViews.element(boundBy: index)
                let limit = 40
                var rewound = 0
                while rewound < limit, try scroll(area, down: false) { rewound += 1 }
                guard rewound < limit else { throw SweepError.limit(screen, index) }
                if rewound > 0 {
                    let passed = try auditPosition(screen, location: "\(index)-top")
                    clean = clean && passed
                }
                var stops = 0
                while stops < limit, try scroll(area, down: true) {
                    stops += 1
                    let passed = try auditPosition(screen, location: "\(index)-\(stops)")
                    clean = clean && passed
                }
                guard stops < limit else { throw SweepError.limit(screen, index) }
                print("AUDITED [\(screen)] area \(index + 1): \(stops + 1) positions")
            }
            guard app.scrollViews.count == count else { throw SweepError.missingArea(screen) }
        } catch {
            print("AUDIT [\(screen)] incomplete scroll coverage: \(error)")
            photo("audit-incomplete-\(screen)")
            throw error
        }
        if clean { print("AEGIS_AUDIT_OK [\(screen)] areas=\(count)") }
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
        let view = viewport(of: area)
        guard view.height > 80, view.width > 0 else { throw SweepError.invalidViewport(view) }
        let before = try landmarks(in: area, viewport: view)
        guard !before.isEmpty else { throw SweepError.missingContent(view) }
        #if os(macOS)
        let amount = min(160, view.height / 2)
        area.scroll(byDeltaX: 0, deltaY: down ? -amount : amount)
        #else
        let frame = area.frame
        func point(_ fraction: CGFloat) -> XCUICoordinate {
            let x = (view.midX - frame.minX) / frame.width
            let y = (view.minY + view.height * fraction - frame.minY) / frame.height
            return area.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        let low = point(0.8), high = point(0.3)
        (down ? low : high).press(forDuration: 0.05, thenDragTo: down ? high : low,
                                  withVelocity: .default, thenHoldForDuration: 0.3)
        #endif
        Thread.sleep(forTimeInterval: 0.8)
        let after = try landmarks(in: area, viewport: view)
        guard !after.isEmpty else { throw SweepError.missingContent(view) }
        return before.count != after.count || zip(before, after).contains { pair in
            pair.0.key != pair.1.key || abs(pair.0.y - pair.1.y) > 2
        }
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

    func testAuditRehearsal() throws {
        continueAfterFailure = true
        XCUIDevice.shared.appearance = .light
        XCUIDevice.shared.orientation = .portrait
        launch()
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
        try photo("38-largest-protection", showing: "concernTitle")
        try audit("largest-protection")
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
        try photo("39-dark-protection", showing: "concernTitle")
        try audit("dark-protection")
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
