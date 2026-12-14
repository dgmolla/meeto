import XCTest

/// The parent loop, on this device only: setup, the quiet done summary, the miss card with four actions,
/// and the adjustment after two misses. The hour of the day is pinned so these never depend on the clock.
final class ParentLoopUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(hour: Int, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-clock-hour", "\(hour)"] + extra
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

    func setUpPlan(reward: String) {
        XCTAssertTrue(app.otherElements["loopNotSetUp"].exists || app.staticTexts["loopNotSetUp"].exists, "no plan yet")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5))
        let field = app.textFields["planReward"]
        field.tap(); field.typeText(reward)
        app.buttons["planSave"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 5))
    }

    func exists(_ id: String) -> Bool { app.staticTexts[id].exists || app.otherElements[id].exists }

    func testSetupThenWaitingBeforeTheDeadlineAndTheReportsFooterSaysOnlyWhatAGrownUpSharesLeaves() {
        launch(hour: 10)
        openMayaPage()
        // The privacy page's promise: This week has Share the week, so the footer must not say nothing leaves the device.
        XCTAssertEqual(app.staticTexts["onDeviceOnly"].label,
                       "No account. Meadow itself sends nothing. Only what a grown-up chooses to share leaves this device.")
        setUpPlan(reward: "Pick a story")
        XCTAssertTrue(app.staticTexts["loopWaiting"].waitForExistence(timeout: 3))
        XCTAssertFalse(exists("missCardText"), "nothing to do before the deadline")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.textFields["planReward"].value as? String, "Pick a story", "the plan is kept and editable")
    }

    /// Guards a review finding: the kid page is a sheet with no text size cap, and four actions in two columns broke
    /// "tomorrow" and "Shorter" mid-word at the largest size. Each action's words read whole there.
    func testAtTheLargestTextSizeTheFourMissActionsReadWhole() {
        launch(hour: 20, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMayaPage()
        setUpPlan(reward: "")
        XCTAssertTrue(app.staticTexts["missCardText"].waitForExistence(timeout: 5))
        for (action, words) in [("nudge", "Nudge"), ("restDay", "Rest day"), ("moveToTomorrow", "Move to tomorrow"), ("shorterToday", "Shorter today")] {
            let button = app.buttons["miss-\(action)"]
            scrollOnKidPage(to: button)
            let read = ScreenText.lines(in: button, of: app).joined(separator: " ")
            XCTAssertEqual(read.replacingOccurrences(of: "-", with: ""), words, "\(action) reads whole: \(read)")
            TapTarget.assertFullFrame(button, in: app, picture: "miss-\(action)-largest")
        }
    }

    /// Swipes the kid page until the whole element shows inside its scroll view.
    func scrollOnKidPage(to element: XCUIElement) {
        let page = app.scrollViews.containing(.staticText, identifier: "kidPageTitle").firstMatch
        for _ in 0..<10 where element.frame.maxY > page.frame.maxY || element.frame.minY < page.frame.minY {
            if element.frame.maxY > page.frame.maxY { page.swipeUp(velocity: .slow) } else { page.swipeDown(velocity: .slow) }
        }
    }

    func testAfterTheDeadlineOneMissCardWithFourActions() {
        launch(hour: 20)
        openMayaPage()
        setUpPlan(reward: "")
        XCTAssertTrue(app.staticTexts["missCardText"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["missCardText"].label, "Maya hasn't done today's session yet.")
        for action in ["nudge", "restDay", "moveToTomorrow", "shorterToday"] { XCTAssertTrue(app.buttons["miss-\(action)"].exists, action) }
        XCTAssertTrue(app.staticTexts["missScript"].exists, "a supportive thing to say")
        app.buttons["miss-moveToTomorrow"].tap()
        XCTAssertTrue(app.staticTexts["loopMoved"].waitForExistence(timeout: 3))
    }

    func testRestDayFromTheMissCardProtectsTheStreak() {
        launch(hour: 20)
        openMayaPage()
        setUpPlan(reward: "")
        app.buttons["miss-restDay"].tap()
        XCTAssertTrue(app.staticTexts["loopRest"].waitForExistence(timeout: 3))
    }

    func testNudgeAndShorterTodayAreConfirmed() {
        launch(hour: 20)
        openMayaPage()
        setUpPlan(reward: "")
        app.buttons["miss-shorterToday"].tap()
        XCTAssertTrue(app.staticTexts["actionTaken"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["actionTaken"].label, "Done: Shorter today.")
        // The card stays in its miss state after an action, so the second press fits in the same test.
        app.buttons["miss-nudge"].tap()
        XCTAssertEqual(app.staticTexts["actionTaken"].label, "Done: Nudge.")
    }

    func testTwoMissesInARowSuggestAdjustingInsteadOfAnotherAlert() {
        launch(hour: 20, extra: ["-uitest-misses"])
        openMayaPage()
        XCTAssertTrue(app.staticTexts["adjustText"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["adjustText"].label.contains("two days in a row"))
        XCTAssertFalse(exists("missCardText"), "no third alert that reads like the first two")
        XCTAssertTrue(app.buttons["adjustSmaller"].exists); XCTAssertTrue(app.buttons["adjustTime"].exists)
        app.buttons["adjustSmaller"].tap()
        XCTAssertTrue(app.staticTexts["adjustTaken"].waitForExistence(timeout: 3), "the card confirms the smaller goal")
        XCTAssertTrue(app.staticTexts["adjustScript"].exists)
    }

    /// MDW-100 part 2: the Today tab says what to do and what to say, without opening the kid's page.
    func testTodayTabShowsEachKidsOneActionWhatToSayAndHowToHelp() {
        launch(hour: 10)
        openMayaPage()
        XCTAssertTrue(app.staticTexts["loopNotSetUp"].exists)
        app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.staticTexts["todayAction-Maya"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["todayAction-Maya"].label.contains("where you are"), "a seeded kid has no placement yet, so the first step is the starting check")
        app.buttons["open-Maya"].tap(); setUpPlan(reward: ""); app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.staticTexts["todaySay-Maya"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["todayAction-Maya"].label.hasPrefix("Nothing to do yet"))
        XCTAssertFalse(app.staticTexts["todayTip-Maya"].exists, "the how-to-help line starts closed")
        app.buttons["todayTipRow-Maya"].tap()
        XCTAssertTrue(app.staticTexts["todayTip-Maya"].waitForExistence(timeout: 3), "the row opens today's how-to-help line")
        XCTAssertEqual(app.buttons["todayTipRow-Maya"].value as? String, "expanded")
    }

    /// The choices sit on the Today card itself and the card remembers what was chosen.
    func testTodayCardCarriesTheFourChoicesAndRemembersTheOneTaken() {
        launch(hour: 20)
        openMayaPage(); setUpPlan(reward: ""); app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.staticTexts["todayAction-Maya"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["todayAction-Maya"].label, "Choose one.")
        XCTAssertTrue(app.staticTexts["today-missScript-Maya"].label.contains("What would make it easier"))
        for a in ["nudge", "restDay", "moveToTomorrow", "shorterToday"] { XCTAssertTrue(app.buttons["today-miss-\(a)-Maya"].exists, a) }
        app.buttons["today-miss-nudge-Maya"].tap()
        XCTAssertTrue(app.staticTexts["today-actionTaken-Maya"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["today-actionTaken-Maya"].label, "Done: Nudge.")
        XCTAssertFalse(app.staticTexts["todayAction-Maya"].exists, "no second ask after the choice")
    }

    func testTodayCardOffersTheTwoGentlerChoicesAfterTwoMisses() {
        launch(hour: 20, extra: ["-uitest-misses"])
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["today-adjustSmaller-Maya"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["today-adjustTime-Maya"].exists)
        XCTAssertTrue(app.staticTexts["todayAction-Maya"].label.contains("missed two days in a row"), "the card says why")
        XCTAssertFalse(app.buttons["today-miss-nudge-Maya"].exists, "no third alert that reads like the first two")
        app.buttons["today-adjustSmaller-Maya"].tap()
        XCTAssertTrue(app.staticTexts["today-adjustTaken-Maya"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["todayAction-Maya"].exists)
    }

    func testTodayCardForAFinishedDayShowsTheSentenceOnceAndTheClosedTip() {
        launch(hour: 10)
        openMayaPage(); setUpPlan(reward: "")
        app.buttons["kidPageBack"].tap(); app.buttons["manageDone"].tap()
        finishTheDay()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.staticTexts["todaySentence-Maya"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["todaySentence-Maya"].label.hasPrefix("6 of 6, passed Parts of 5 on their own."))
        XCTAssertTrue(app.staticTexts["todaySay-Maya"].exists)
        XCTAssertTrue(app.buttons["todayTipRow-Maya"].exists)
        XCTAssertFalse(app.staticTexts["todayTip-Maya"].exists)
    }

    /// Plays today's session through to the close screen and back to the meadow.
    func finishTheDay() {
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                let answer = ProblemReader.answer(app) ?? 0
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        app.buttons["meadowButton"].tap()
    }

    func testAFinishedDayShowsTheQuietSummaryAndSomethingWarmToSay() {
        launch(hour: 10)
        openMayaPage()
        setUpPlan(reward: "")
        app.buttons["kidPageBack"].tap()
        app.buttons["manageDone"].tap()
        finishTheDay()
        openMayaPage()
        XCTAssertTrue(app.staticTexts["loopDone"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["loopSentence"].label, "6 of 6, passed Parts of 5 on their own.")
        XCTAssertTrue(app.staticTexts["loopScript"].exists)
    }

    /// Guards a bug fix: the three text buttons on a kid's page reported targets shorter than 44 pt ("Where Maya starts": 19.5 pt).
    /// A placement from a month ago (-uitest-report) shows "Where Maya starts".
    func testTheSmallButtonsOnAKidsPageAreFullSizeTargets() {
        launch(hour: 10, extra: ["-uitest-report"])
        openMayaPage()
        TapTarget.assertFullTarget(app.buttons["summary-Maya"], in: app, picture: "kid-page") {
            app.buttons["summaryDone"].waitForExistence(timeout: 3)
        }
        app.buttons["summaryDone"].tap()
        TapTarget.assertFullTarget(app.buttons["rest-Maya"], in: app) {
            app.staticTexts["restGranted-Maya"].waitForExistence(timeout: 3)
        }
        TapTarget.assertFullTarget(app.buttons["kidPageBack"], in: app) {
            app.staticTexts["kidPageTitle"].waitForNonExistence(timeout: 3)
        }
    }

    /// Guards a bug fix: at the smallest text size Back on a kid's page reported a target 43 pt wide.
    func testBackOnAKidsPageIsAFullSizeTargetAtTheSmallestTextSize() {
        launch(hour: 10, extra: TapTarget.smallestTextSize)
        openMayaPage()
        TapTarget.assertFullFrame(app.buttons["kidPageBack"], in: app, picture: "kid-page-smallest-text")
    }

    /// Guards a bug fix: Cancel on the daily plan reported a target 21.5 pt tall.
    func testCancelOnTheDailyPlanIsAFullSizeTarget() {
        launch(hour: 10)
        openMayaPage()
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5))
        TapTarget.assertFullTarget(app.buttons["planCancel"], in: app, picture: "daily-plan") {
            app.staticTexts["planTitle"].waitForNonExistence(timeout: 3)
        }
    }

    /// Guards a bug fix: at the largest text size on an iPhone SE the daily plan was wider than the screen and cut at both
    /// edges ("ya gets a friendly", "ancel"), because its two quiet-hours time pickers kept one row wider than the screen.
    func testAtTheLargestTextSizeTheDailyPlanFitsTheScreenAndStillSaves() {
        // The largest system text size. The sheet does not take the grown-up screens' cap, so it is drawn at this size.
        launch(hour: 10, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMayaPage()
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5))
        assertPlanFitsTheScreen()

        // The pixels, as a grown-up reads them: a button's label keeps its whole word even where the screen cuts it ("ancel").
        let save = app.buttons["planSave"], cancel = app.buttons["planCancel"]
        // Save and Cancel sit in the page's bar, above the scrolling content, so they are always on screen.
        XCTAssertTrue(app.windows.firstMatch.frame.contains(save.frame) && app.windows.firstMatch.frame.contains(cancel.frame), "the bar's buttons are on screen")
        XCTAssertEqual(ScreenText.lines(in: save, of: app), ["Save"])
        XCTAssertEqual(ScreenText.lines(in: cancel, of: app), ["Cancel"])
        TapTarget.assertFullFrame(cancel, in: app, picture: "daily-plan-largest-text")

        // Save and Cancel still work at this size.
        let field = app.textFields["planReward"]
        field.tap(); field.typeText("Pick a story")
        save.tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForNonExistence(timeout: 5), "Save closes the plan")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["planReward"].value as? String, "Pick a story", "the plan was saved")
        cancel.tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForNonExistence(timeout: 5), "Cancel closes the plan")
    }

    /// Guards a bug fix: at the standard text sizes, the default included, the "to" between the two quiet-hours times was
    /// squeezed to 0 pt and never drawn on an iPhone SE and an iPhone 17 Pro, so the row read "Quiet hours 9:00 PM 7:00 AM".
    func testAtEveryStandardTextSizeQuietHoursShowsToBetweenItsTimes() {
        for size in ["XS", "S", "M", "L", "XL", "XXL", "XXXL"] {
            launch(hour: 10, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            openMayaPage()
            app.buttons["openPlan"].tap()
            XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5))

            let start = app.datePickers["planQuietStart"].frame, end = app.datePickers["planQuietEnd"].frame
            let to = app.staticTexts["to"], title = app.staticTexts["Quiet hours"]
            XCTAssertGreaterThan(to.frame.width, 0, "\(size): to is drawn, not squeezed to nothing")
            XCTAssertTrue(start.maxX <= to.frame.minX && to.frame.maxX <= end.minX, "\(size): to sits between the times")
            XCTAssertTrue((start.minY...start.maxY).contains(to.frame.midY), "\(size): to is on the times' line")
            XCTAssertEqual(ScreenText.lines(in: to, of: app), ["to"], "\(size): the screen shows to")
            // The title may wrap between its words, never inside one.
            XCTAssertEqual(ScreenText.lines(in: title, of: app).joined(separator: " "), "Quiet hours", "\(size): the title reads whole")
            XCTAssertFalse(title.frame.intersects(start), "\(size): the title is clear of the times")
            assertPlanFitsTheScreen(at: size)
        }
    }

    /// Every word and control in the daily plan lies inside the screen and is drawn, not squeezed to nothing.
    func assertPlanFitsTheScreen(at size: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        let sheet = app.scrollViews.containing(.staticText, identifier: "planTitle").firstMatch
        let parts = [XCUIElement.ElementType.staticText, .button, .datePicker, .textField]
            .flatMap { sheet.descendants(matching: $0).allElementsBoundByIndex }
        XCTAssertGreaterThan(parts.count, 10, "the sheet's words and controls are found", file: file, line: line)
        for part in parts {
            let name = (size.isEmpty ? "" : "\(size): ") + (part.identifier.isEmpty ? part.label : part.identifier)
            let frame = part.frame
            // Frames read on a 3x screen can come back a thousandth of a point past the edge.
            XCTAssertGreaterThanOrEqual(frame.minX, window.minX - 0.001, "\(name) starts inside the screen", file: file, line: line)
            XCTAssertLessThanOrEqual(frame.maxX, window.maxX + 0.001, "\(name) ends inside the screen", file: file, line: line)
            XCTAssertGreaterThan(frame.width, 0, "\(name) is drawn, not squeezed to nothing", file: file, line: line)
        }
    }

    /// Swipes the daily plan until the element's whole height shows inside the sheet, which starts below the top of the window.
    func scrollOnScreen(_ element: XCUIElement) {
        let sheet = app.scrollViews.containing(.staticText, identifier: "planTitle").firstMatch
        func below() -> Bool { element.frame.maxY > sheet.frame.maxY }
        func above() -> Bool { element.frame.minY < sheet.frame.minY }
        for _ in 0..<10 where below() || above() {
            if below() { sheet.swipeUp(velocity: .slow) } else { sheet.swipeDown(velocity: .slow) }
        }
        XCTAssertFalse(below() || above(), "\(element.identifier) shows whole inside the sheet")
    }

    /// Review screenshots. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureParentScreensForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launch(hour: 20)
        openMayaPage(); shot("pl1-kid-page-not-set-up")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5)); shot("pl2-plan-editor")
        let field = app.textFields["planReward"]; field.tap(); field.typeText("Pick tonight's story")
        app.buttons["planSave"].tap()
        XCTAssertTrue(app.staticTexts["missCardText"].waitForExistence(timeout: 5)); shot("pl3-miss-card")
        launch(hour: 20, extra: ["-uitest-misses"])
        openMayaPage()
        XCTAssertTrue(app.staticTexts["adjustText"].waitForExistence(timeout: 5)); shot("pl4-two-misses")
    }

    /// Review screenshots of the Today card in each open state at the system's largest text size. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureTodayAtTheLargestTextForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        func openToday() {
            app.buttons["homeGrownUps"].tap()
            XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
            let n = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
            app.buttons["\(n[0] * n[1])"].tap()
        }
        launch(hour: 20, extra: largest)
        openMayaPage(); setUpPlan(reward: ""); app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.buttons["today-miss-nudge-Maya"].waitForExistence(timeout: 5)); shot("xl1-today-not-done")
        app.swipeUp(); shot("xl1b-today-not-done-lower")
        launch(hour: 20, extra: ["-uitest-misses"] + largest)
        openToday()
        XCTAssertTrue(app.buttons["today-adjustSmaller-Maya"].waitForExistence(timeout: 5)); shot("xl2-today-two-misses")
        app.swipeUp(); shot("xl2b-today-two-misses-lower")
        launch(hour: 10, extra: largest)
        openMayaPage(); setUpPlan(reward: "")
        app.buttons["kidPageBack"].tap(); app.buttons["manageDone"].tap()
        finishTheDay()
        openToday()
        XCTAssertTrue(app.buttons["todayTipRow-Maya"].waitForExistence(timeout: 5)); shot("xl3-today-done")
        app.buttons["todayTipRow-Maya"].tap()
        XCTAssertTrue(app.staticTexts["todayTip-Maya"].waitForExistence(timeout: 3)); app.swipeUp(); shot("xl3b-today-done-tip-open")
    }

    /// Plan, Family and the kid page, at the default and the largest text size: the pictures for the Plan timeline and the Family tab.
    func testCapturePlanAndFamilyForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        for (suffix, extra) in [("", [String]()), ("-largest", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])] {
            launch(hour: 10, extra: ["-uitest-misses", "-uitest-report"] + extra)
            app.buttons["homeGrownUps"].tap()
            XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
            let n = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
            app.buttons["\(n[0] * n[1])"].tap()
            XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 5))
            app.tabBars.buttons["Plan"].tap()
            XCTAssertTrue(app.staticTexts["planTabTitle"].waitForExistence(timeout: 5)); shot("plan\(suffix)")
            app.swipeUp(); shot("plan\(suffix)-2")
            app.tabBars.buttons["Family"].tap()
            XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 5)); shot("family\(suffix)")
            app.swipeUp(); shot("family\(suffix)-2")
            app.tabBars.buttons["Today"].tap()
            app.buttons["open-Maya"].tap()
            XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 5))
            app.swipeUp(); shot("kidpage\(suffix)")
        }
    }

    /// Review screenshots of the grown-up screens, the four tabs and a page pushed from Progress. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureGrownUpPagesForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launch(hour: 10, extra: ["-uitest-report", "-uitest-kids"])
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5)); shot("g1-gate")
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["open-Maya"].waitForExistence(timeout: 5)); shot("g2-grown-ups")
        app.buttons["open-Maya"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 5))
        setUpPlan(reward: "A story")
        shot("g3-kid-waiting")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5)); shot("g5-plan")
        app.buttons["planCancel"].tap()
        app.buttons["openWeekly"].tap(); XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5)); shot("g6-week")
        app.buttons["weeklyDone"].tap()
        app.buttons["openMonthly"].tap(); XCTAssertTrue(app.staticTexts["monthlyTitle"].waitForExistence(timeout: 5)); shot("g7-month")
        app.buttons["monthlyDone"].tap()
        app.buttons["summary-Maya"].tap(); XCTAssertTrue(app.staticTexts["summaryTitle"].waitForExistence(timeout: 5)); shot("g8-start")
        app.buttons["summaryDone"].tap()
        app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 5)); shot("t1-today")
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["progressTitle"].waitForExistence(timeout: 5)); shot("t2-progress")
        app.swipeUp(); shot("t2a-progress-path"); app.swipeUp(); app.swipeUp(); shot("t2c-progress-since-start-sessions")
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5)); shot("t2b-progress-week-pushed")
        app.buttons["weeklyDone"].tap()
        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(app.staticTexts["planTabTitle"].waitForExistence(timeout: 5)); shot("t3-plan")
        app.tabBars.buttons["Family"].tap()
        XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 5)); shot("t4-family")
        launch(hour: 20)
        openMayaPage(); setUpPlan(reward: "")
        XCTAssertTrue(app.staticTexts["missCardText"].waitForExistence(timeout: 5)); shot("g4-kid-not-yet")
        app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.buttons["today-miss-nudge-Maya"].waitForExistence(timeout: 5)); shot("t1b-today-not-done")
        launch(hour: 20, extra: ["-uitest-misses"])
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let n2 = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(n2[0] * n2[1])"].tap()
        XCTAssertTrue(app.buttons["today-adjustSmaller-Maya"].waitForExistence(timeout: 5)); shot("t1c-today-two-misses")
        launch(hour: 10)
        openMayaPage(); setUpPlan(reward: "")
        app.buttons["kidPageBack"].tap(); app.buttons["manageDone"].tap()
        finishTheDay()
        openMayaPage()
        XCTAssertTrue(app.staticTexts["loopDone"].waitForExistence(timeout: 5)); shot("g3b-kid-done")
        app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.buttons["todayTipRow-Maya"].waitForExistence(timeout: 5)); shot("t1d-today-done")
        app.buttons["todayTipRow-Maya"].tap()
        XCTAssertTrue(app.staticTexts["todayTip-Maya"].waitForExistence(timeout: 3)); shot("t1e-today-done-tip-open")
    }
}
