import XCTest

/// Every grown-up page, scrolled at the largest text size, keeps its words out from under the clock and battery.
/// Guards a bug fix: on an iPhone SE the gate's title and the first-run form scrolled under the status bar's clock, while
/// Kids on this device and the sheets stopped below it. A scroll view draws nothing outside its own frame, so a page whose
/// scroll view starts below the status bar cannot draw under it; one that meets the top of the safe area reaches the
/// top of the screen.
final class StatusBarUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra + GateLayoutUITests.largestTextSize
        app.launch()
    }

    func testAtTheLargestTextSizeTheFirstRunPagesScrollBelowTheStatusBar() {
        launch(["-uitest-noprofiles"])
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        assertScrollsBelowStatusBar(page: "gateTitle", end: "gateChoice-3", mayFit: true, picture: "first-run-gate")
        FirstRun.passGate(app)
        assertScrollsBelowStatusBar(page: "formTitle", end: "age-13", picture: "first-run-form")
    }

    func testAtTheLargestTextSizeTheGrownUpPagesScrollBelowTheStatusBar() {
        launch(["-uitest-report", "-uitest-kids"])
        app.buttons["homeGrownUps"].tap()
        assertScrollsBelowStatusBar(page: "gateTitle", end: "gateChoice-3", mayFit: true, picture: "home-gate")
        FirstRun.passGate(app)
        assertScrollsBelowStatusBar(page: "todayTitle", end: "open-Aaliyah-Rose", mayFit: true, picture: "today")
        for (tab, page, end, picture) in [("Progress", "progressTitle", "progress-monthly-Aaliyah-Rose", "progress"),
                                          ("Plan", "planTabTitle", "plan-open-Aaliyah-Rose", "plan"),
                                          ("Family", "familyTitle", "privacyNote", "family")] {
            app.tabBars.buttons[tab].tap()
            assertScrollsBelowStatusBar(page: page, end: end, picture: picture)
        }
        app.tabBars.buttons["Today"].tap()
        app.buttons["open-Maya"].tap()
        assertScrollsBelowStatusBar(page: "kidPageTitle", end: "remove-Maya", picture: "kid-page")
        // `end` is the last thing each page scrolls to; the bar's `close` button never scrolls.
        for (open, page, end, close, picture) in [("openPlan", "planTitle", "planStaysOnDevice", "planCancel", "daily-plan"),
                                                  ("openWeekly", "weeklyTitle", "weeklyFooter", "weeklyDone", "week"),
                                                  ("openMonthly", "monthlyTitle", "monthlyFooter", "monthlyDone", "month"),
                                                  ("summary-Maya", "summaryTitle", "summaryShortOnPurpose", "summaryDone", "where-they-start")] {
            app.buttons[open].tap()
            assertScrollsBelowStatusBar(page: page, end: end, picture: picture)
            app.buttons[close].tap()
            XCTAssertTrue(app.staticTexts[page].waitForNonExistence(timeout: 5), "\(close) closes \(page)")
        }
    }

    /// The scroll view holding `page` starts below the status bar, at rest and scrolled until `end` shows.
    /// `mayFit`: the gate has no scroll view wherever it fits the screen, and then cannot scroll under the status bar.
    func assertScrollsBelowStatusBar(page: String, end: String, mayFit: Bool = false, picture: String,
                                     file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[page].waitForExistence(timeout: 5), page, file: file, line: line)
        let statusBar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        XCTAssertTrue(statusBar.exists, "the status bar is found", file: file, line: line)
        let scroll = app.scrollViews.containing(.staticText, identifier: page).firstMatch
        guard scroll.exists else { return XCTAssertTrue(mayFit, "\(page) scrolls", file: file, line: line) }
        func startsBelowStatusBar(_ moment: String) {
            XCTAssertGreaterThanOrEqual(scroll.frame.minY, statusBar.frame.maxY,
                                        "\(page) \(moment): its scroll view starts below the status bar", file: file, line: line)
        }
        startsBelowStatusBar("at rest")
        // A drag that holds before letting go stops without a flick, with the title where it crosses the status bar.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        TapTarget.save(app, "\(picture)-scrolled")
        let last = app.descendants(matching: .any).matching(identifier: end).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 5), "\(end) exists, so the end of \(page) is a real place", file: file, line: line)
        for _ in 0..<15 where last.frame.maxY > scroll.frame.maxY { scroll.swipeUp() }
        XCTAssertLessThanOrEqual(last.frame.maxY, scroll.frame.maxY, "\(page) scrolls to \(end)", file: file, line: line)
        TapTarget.save(app, "\(picture)-end")
        startsBelowStatusBar("scrolled to its end")
    }
}
