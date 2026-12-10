import XCTest

/// The weekly report and the monthly conference view, for the grown-up only, and the 4-week re-check.
final class ReportsUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-report"] + extra
        app.launch()
    }

    func openMayaPage() {
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["open-Maya"].waitForExistence(timeout: 5))
        app.buttons["open-Maya"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 5))
    }

    func label(_ id: String) -> String { (app.staticTexts[id].exists ? app.staticTexts[id] : app.otherElements[id]).label }

    func testTheWeeklyReportTellsTheWeekInPlainWords() {
        launch(); openMayaPage()
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["weeklyTitle"].label, "Maya's week")
        XCTAssertTrue(app.staticTexts["weeklyDays"].label.hasPrefix("Done on 5 days"), app.staticTexts["weeklyDays"].label)
        XCTAssertTrue(label("weeklyPracticed").contains("Count objects to 20"))
        XCTAssertTrue(label("weeklyTime").contains("About 10 minutes a day."), label("weeklyTime"))
        XCTAssertTrue(label("weeklyPraise").contains("on your own"), "something specific to praise: \(label("weeklyPraise"))")
        XCTAssertTrue(label("weeklyNext").contains("Next:"))
        app.buttons["weeklyDone"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 3))
    }

    func testTheMonthlyViewComparesWithTheSchoolYearForTheParentOnly() {
        launch(); openMayaPage()
        app.buttons["openMonthly"].tap()
        XCTAssertTrue(app.staticTexts["monthlyTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(label("monthlyLevel").contains("school year"))
        XCTAssertTrue(label("monthlyStart").contains("Parts of 5"))
        XCTAssertTrue(label("monthlyPlan").count > 0)
        XCTAssertTrue(app.buttons["startRecheck"].exists, "a month has passed since placement")
    }

    /// Guards a review finding: the month sheet gets no text size cap, and the figure of skills done at the start and now
    /// was one row that wrapped "start" and "skills" mid-word at the largest size. It stacks there and every word reads whole.
    func testAtTheLargestTextSizeTheMonthFigureReadsWhole() {
        launch(extra: ["-uitest-passed", "4", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])   // passed skills make the month figure show start and now
        openMayaPage()
        app.buttons["openMonthly"].tap()
        let figure = app.descendants(matching: .any).matching(identifier: "monthlyProgress").firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 5))
        // Scrolled by its own scroll view's frame, the way the page shows it: under the bar above it is not on screen.
        let page = app.scrollViews.containing(.staticText, identifier: "monthlyTitle").firstMatch
        TapTarget.save(app, "month-figure-largest-top")
        // A held drag moves the page a known distance; a slow swipe did not move this sheet at all.
        func drag(from: CGFloat, to: CGFloat) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        for _ in 0..<4 where figure.frame.maxY > page.frame.maxY { drag(from: 0.7, to: 0.55) }
        for _ in 0..<4 where figure.frame.minY < page.frame.minY { drag(from: 0.55, to: 0.7) }
        TapTarget.save(app, "month-figure-largest")
        XCTAssertGreaterThanOrEqual(figure.frame.minX, page.frame.minX, "the figure starts inside the page")
        XCTAssertLessThanOrEqual(figure.frame.maxX, page.frame.maxX, "the figure ends inside the page")
        XCTAssertTrue(page.frame.contains(figure.frame), "the figure shows whole inside the page: \(figure.frame) in \(page.frame)")
        let read = ScreenText.lines(in: figure, of: app).joined(separator: " ")
        for words in ["at the start", "now", "skills done on their own"] {
            XCTAssertTrue(read.contains(words), "\"\(words)\" reads whole: \(read)")
        }
    }

    func testTheKidNeverSeesTheComparisonOrTheReports() {
        launch()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        for id in ["monthlyLevel", "weeklyTitle", "openWeekly", "openMonthly"] {
            XCTAssertFalse(app.staticTexts[id].exists || app.buttons[id].exists || app.otherElements[id].exists, id)
        }
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.waitForExistence(timeout: 5))
        for word in ["grade", "below", "behind", "school year"] {
            for text in app.staticTexts.allElementsBoundByIndex.map(\.label) { XCTAssertFalse(text.lowercased().contains(word), "\"\(text)\" on the kid's meadow") }
        }
    }

    func testTheRecheckIsFriendlyAndShowsGainWithoutChangingProgress() {
        launch(); openMayaPage()
        app.buttons["openMonthly"].tap()
        XCTAssertTrue(app.buttons["startRecheck"].waitForExistence(timeout: 5))
        app.buttons["startRecheck"].tap()
        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["placementTitle"].label, "Let's see how far you've come")
        for word in ["test", "exam", "score", "grade", "quiz"] { for t in app.staticTexts.allElementsBoundByIndex.map(\.label) { XCTAssertFalse(t.lowercased().contains(word), "\"\(t)\"") } }
        app.buttons["placementStart"].tap()
        var count = 0
        while !app.staticTexts["placementDoneTitle"].exists && count < 30 {
            count += 1
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                XCTAssertFalse(app.buttons["hintButton"].exists, "no hints in the re-check")
                let answer = ProblemReader.answer(app) ?? 0
                if app.buttons["checkTapped"].exists { for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }; app.buttons["checkTapped"].tap() }
                else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["placementDoneTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["placementDoneTitle"].label, "Look how far you've come!")
        app.buttons["placementDone"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "progress is untouched: Maya still goes straight to today")
        openMayaPage()
        app.buttons["openMonthly"].tap()
        XCTAssertTrue(app.staticTexts["recheckGain"].waitForExistence(timeout: 5), "the gain from the first check is shown")
    }

    /// Review screenshots. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureReportsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launch(); openMayaPage(); shot("rp1-kid-page")
        app.buttons["openWeekly"].tap(); XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5)); shot("rp2-weekly")
        app.buttons["weeklyDone"].tap()
        app.buttons["openMonthly"].tap(); XCTAssertTrue(app.staticTexts["monthlyTitle"].waitForExistence(timeout: 5)); shot("rp3-monthly")
    }
}
