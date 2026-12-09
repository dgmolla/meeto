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

    /// The seed has an 8-minute session 5 days ago, a 12-minute one 2 days ago and a rest day 4 days ago.
    func testTheWeekIsSevenBarsWithMinutesAndNoMarkForAMissedDay() {
        launch(["-uitest-report"])
        let v = values(ofBarsIn: "progress")
        XCTAssertEqual(v.count, 7, "one bar a day: \(v)")
        XCTAssertEqual(v.filter { $0 == "8 minutes" }.count, 1); XCTAssertEqual(v.filter { $0 == "12 minutes" }.count, 1)
        XCTAssertEqual(v.filter { $0 == "rest day" }.count, 1)
        XCTAssertEqual(v.filter { $0 == "no session" }.count, 4, "a day without a session is plain, never a miss")
    }

    func testTheWeeklyReportDrawsTheSameBars() {
        launch(["-uitest-report"])
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(values(ofBarsIn: "weekly").filter { $0.hasSuffix("minutes") }.sorted(), ["12 minutes", "8 minutes"])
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
        let first = text("sessionRow-0"), second = text("sessionRow-1")
        XCTAssertTrue(first.contains("12 minutes"), first)
        XCTAssertFalse(first.contains("Did it on their own"), first)
        XCTAssertTrue(second.contains("8 minutes") && second.contains("Did it on their own"), second)
    }

    func testWithNoSessionsTheListSaysSoPlainly() {
        launch()
        XCTAssertEqual(text("sessionsEmpty"), "No sessions yet.")
    }

    func testAtTheLargestTextSizeTheBarsStayInsideThePage() {
        launch(["-uitest-report"] + GateLayoutUITests.largestTextSize)
        let bars = app.descendants(matching: .any).matching(identifier: "minutesBars-progress").firstMatch
        XCTAssertTrue(bars.waitForExistence(timeout: 5))
        TapTarget.save(app, "progress-largest")
        XCTAssertGreaterThanOrEqual(bars.frame.minX, 0)
        XCTAssertLessThanOrEqual(bars.frame.maxX, app.frame.maxX)
        XCTAssertGreaterThan(bars.frame.height, 60)
    }
}
