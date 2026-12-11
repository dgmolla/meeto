import XCTest

/// MDW-100 part 3: the Progress tab draws the week as minutes, lists the learning path with honest marks, says when it is
/// too early to compare since the start, and lists the sessions. Nothing on it may read as a score.
final class ProgressUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.tabBars.buttons["Progress"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["progressTitle"].waitForExistence(timeout: 5))
    }

    func text(_ id: String) -> String {
        let e = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 5), id)
        return e.label
    }

    func values(ofBarsIn scope: String) -> [String] {
        let bars = app.descendants(matching: .any).matching(identifier: "minutesBars-\(scope)").firstMatch
        XCTAssertTrue(bars.waitForExistence(timeout: 5))
        return bars.children(matching: .any).allElementsBoundByIndex.compactMap { $0.value as? String }
    }

    /// The seed logs sessions of 8, 10, 12, 10 and 10 minutes on its five finished days, has a rest day four days ago, and leaves
    /// the day six days ago open: a week the app can really reach.
    func testTheWeekIsSevenBarsWithMinutesAndNoMarkForAMissedDay() {
        launch(["-uitest-report"])
        let v = values(ofBarsIn: "progress")
        XCTAssertEqual(v.count, 7, "one column a day: \(v)")
        XCTAssertEqual(v.filter { $0 == "8 minutes" }.count, 1); XCTAssertEqual(v.filter { $0 == "12 minutes" }.count, 1)
        XCTAssertEqual(v.filter { $0 == "10 minutes" }.count, 3)
        XCTAssertEqual(v.filter { $0 == "rest day" }.count, 1)
        XCTAssertEqual(v.filter { $0 == "no session" }.count, 1, "the one open day is plain, never a miss")
        XCTAssertEqual(text("weekFigureNote-progress"), "Minutes show the routine, not how much was learned.")
    }

    /// MDW-100: "Too early to compare" replaces "1 → 1" on the month page as well, for a kid with no starting check.
    func testTheMonthPageSaysTooEarlyInsteadOfAStartAndNowFigure() {
        launch()
        app.buttons["openMonthly"].tap()
        let since = app.descendants(matching: .any)["monthlySince"]
        XCTAssertTrue(since.waitForExistence(timeout: 5))
        XCTAssertTrue(since.label.contains("Too early to compare"), since.label)
        XCTAssertFalse(app.descendants(matching: .any)["monthlyProgress"].exists, "no start-and-now figure while it is too early")
    }

    func testTheWeeklyReportRenamesStillShakyAndShowsOneWeekFigure() {
        launch(["-uitest-report"])
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["NEEDS MORE PRACTICE"].exists || app.staticTexts["Needs more practice"].exists)
        XCTAssertFalse(app.staticTexts["STILL SHAKY"].exists || app.staticTexts["Still shaky"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["weekStrip"].exists, "the old strip no longer stacks over the bars")
    }

    /// MDW-132 piece 3: Share the week opens the system share sheet; nothing is sent by the app.
    func testShareTheWeekOpensTheShareSheet() {
        launch(["-uitest-report"])
        app.buttons["openWeekly"].tap()
        let share = app.buttons["shareWeek"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        for _ in 0..<6 where !share.isHittable { app.swipeUp() }
        XCTAssertTrue(share.isHittable)
        XCTAssertGreaterThanOrEqual(share.frame.height, 44)
        share.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8) || app.buttons["Copy"].waitForExistence(timeout: 3), "the share sheet opens")
    }

    func testTheWeeklyReportDrawsTheSameBars() {
        launch(["-uitest-report"])
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(values(ofBarsIn: "weekly").filter { $0.hasSuffix("minutes") }.sorted(), ["10 minutes", "10 minutes", "10 minutes", "12 minutes", "8 minutes"])
    }

    /// Guards the product rule that an unchecked skill is never shown as known: a kid added with no placement has no record of
    /// any skill, so the path must not call one done.
    func testAnUncheckedSkillIsNeverShownAsDoneOnTheirOwn() {
        launch()
        app.tabBars.buttons["Family"].tap()
        app.buttons["addKid"].tap()
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3)); field.tap(); field.typeText("Leo")
        app.buttons["saveProfile"].tap()
        XCTAssertTrue(app.buttons["family-open-Leo"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Progress"].tap()
        app.buttons["switch-Leo"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["pathRow-count20"].waitForExistence(timeout: 5))
        let skills = ["count20", "parts5", "make10", "compare", "add10", "sub10", "add20", "sub20", "place1", "add2", "sub2", "add2r", "sub2r", "place2", "add3"]
        for id in skills {
            let label = app.descendants(matching: .any)["pathRow-\(id)"].label
            XCTAssertFalse(label.contains("Done on their own") || label.contains("review"), "\(id): \(label)")
        }
        XCTAssertTrue(app.descendants(matching: .any)["pathRow-count20"].label.contains("Not checked yet"))
        XCTAssertTrue(app.descendants(matching: .any)["pathRow-sub20"].label.contains("Later"))
        XCTAssertTrue(text("sinceStart").contains("Too early to compare"))
    }

    func testThePathNeverShowsAPercentOrACountOutOfATotal() {
        launch(["-uitest-report"])
        XCTAssertTrue(app.descendants(matching: .any)["pathRow-count20"].waitForExistence(timeout: 5))
        let all = app.staticTexts.allElementsBoundByIndex.map(\.label)
        for t in all {
            XCTAssertFalse(t.contains("%"), t)
            XCTAssertNil(t.range(of: #"\d+ (of|/) \d+"#, options: .regularExpression), t)
            for w in ["score", "grade", "test", "behind"] { XCTAssertFalse(t.lowercased().contains(w), t) }
        }
    }

    func testSinceTheStartSaysTooEarlyWithoutPlacementAndNoPairOfNumbers() {
        launch()
        let t = text("sinceStart")
        XCTAssertTrue(t.contains("Too early to compare"), t)
        XCTAssertFalse(t.contains("→") || t.contains("at the start, "), t)
    }

    func testSinceTheStartComparesOnceThereIsTimeAndPractice() {
        launch(["-uitest-report"])
        XCTAssertFalse(text("sinceStart").contains("Too early"), "placed a month ago with six finished days")
    }

    func testTheSessionListIsNewestFirstAndSaysOnlyWhatAndForHowLong() {
        launch(["-uitest-report"])
        XCTAssertTrue(text("sessionRow-0").contains("Today") && text("sessionRow-0").contains("10 minutes"), text("sessionRow-0"))
        XCTAssertTrue(text("sessionRow-2").contains("12 minutes"), text("sessionRow-2"))
        XCTAssertFalse(text("sessionRow-2").contains("Did it on their own"))
        let oldest = text("sessionRow-4")
        XCTAssertTrue(oldest.contains("8 minutes") && oldest.contains("Did it on their own"), oldest)
    }

    func testWithNoSessionsTheListSaysSoPlainly() {
        launch()
        XCTAssertEqual(text("sessionsEmpty"), "No sessions yet.")
    }

    /// At the largest text size the seven columns cannot hold their words, so the days are a list: each row starts below the one
    /// before it. Seven columns would all start at the same height.
    func testAtTheLargestTextSizeTheDaysAreAListOfRowsStackedDownThePage() {
        launch(["-uitest-report"] + GateLayoutUITests.largestTextSize)
        let list = app.descendants(matching: .any).matching(identifier: "minutesBars-progress").firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        TapTarget.save(app, "progress-largest")
        let rows = list.children(matching: .any).allElementsBoundByIndex.filter { $0.value is String }
        XCTAssertEqual(rows.count, 7, "one row a day")
        XCTAssertEqual(rows.filter { ($0.value as? String)?.hasSuffix("minutes") == true }.count, 5)
        for (above, below) in zip(rows, rows.dropFirst()) {
            XCTAssertGreaterThan(below.frame.minY, above.frame.minY, "rows stack: \(above.label) then \(below.label)")
        }
        XCTAssertLessThanOrEqual(list.frame.maxX, app.frame.maxX)
    }
}
