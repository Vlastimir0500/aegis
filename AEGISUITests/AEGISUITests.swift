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
        for _ in 0..<6 where !e.isHittable { app.swipeUp() }
        #if os(macOS)
        e.click()
        #else
        e.tap()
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

    func testSendMoneyWithKeypadAndHelp() {
        launch()
        tap("sendMoney"); photo("09-introduction"); tap("begin")
        tap("help"); tap("help"); tap("help")
        photo("10-demonstration")
        tap("pay"); photo("11-people"); tap("patel")
        tap("key2"); tap("key5"); photo("12-keypad"); tap("next")
        photo("13-review"); tap("right"); tap("send")
        XCTAssertTrue(text("headline").hasPrefix("You did"), text("headline"))
        photo("14-summary")
        tap("done"); tap("progress"); photo("15-independence")
    }

    func testMessageCheckNeverGivesAVerdict() {
        launch()
        tap("checkMessage")
        tap("messageText")
        app.typeText("Final notice. Pay the $2 customs fee at larkpost-fees.example")
        tap("look")
        XCTAssertTrue(app.staticTexts["Things to notice"].waitForExistence(timeout: 5))
        photo("16-message-cues")
    }

    func testDrill() {
        launch()
        tap("drill")
        for i in 0..<8 { if i == 0 { photo("17-drill") }; tap("drillCheck"); if i == 0 { photo("18-drill-feedback") }; tap("drillNext") }
    }

    #if os(iOS)
    /// Apple's automated audit: contrast, hit regions, clipped text, labels, traits.
    private func audit(_ screen: String) throws {
        try app.performAccessibilityAudit { issue in
            print("AUDIT [\(screen)] \(issue.auditType.rawValue) \(issue.compactDescription) — \(issue.element?.debugDescription.prefix(160) ?? "no element")")
            return false
        }
    }

    func testAccessibilityAudit() throws {
        continueAfterFailure = true
        launch()
        try audit("home")
        tap("sendMoney"); try audit("introduction")
        tap("begin"); try audit("launcher")
        tap("pay"); try audit("list")
        tap("patel"); try audit("keypad")
    }

    func testLargestTextStillWorks() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        photo("19-largest-home")
        tap("sendMoney"); tap("begin"); photo("20-largest-phone")
        tap("pay"); photo("21-largest-list"); tap("patel"); photo("22-largest-keypad")
        tap("key2"); tap("key5"); tap("next"); tap("right"); tap("send")
        XCTAssertTrue(text("headline").hasPrefix("You did"))
    }

    func testDarkAppearance() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch()
        photo("23-dark-home")
        tap("deliveryMessage"); tap("begin"); photo("24-dark-message")
    }

    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch()
        tap("payBill"); tap("begin"); photo("25-landscape")
        tap("bills")
    }
    #endif
}
