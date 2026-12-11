import XCTest

/// Up to three local kids, added and removed only behind the parental gate.
final class ProfilesTests: XCTestCase {
    var app: XCUIApplication!

    func launch(noProfiles: Bool, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + (noProfiles ? ["-uitest-noprofiles"] : []) + extra
        app.launch()
    }

    /// Reads the gate question on screen and returns the right answer, as a grown-up would work it out.
    func gateAnswer() -> Int {
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        return nums[0] * nums[1]
    }

    func passGate() {
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let answer = gateAnswer()
        let tile = app.buttons["\(answer)"]
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        tile.tap()
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 5), "the right answer opens the grown-up screen on its Today tab")
    }

    /// Adding a kid lives on the Family tab; the new kid then shows there, and on Today once that tab is opened.
    func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 3), "the \(name) tab")
        tab.tap()
    }

    func addKid(_ name: String) {
        openTab("Family")
        XCTAssertTrue(app.buttons["addKid"].waitForExistence(timeout: 3))
        app.buttons["addKid"].tap()
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText(name)
        app.buttons["saveProfile"].tap()
        XCTAssertTrue(app.buttons["family-open-\(name)"].waitForExistence(timeout: 3), "\(name) was added")
    }

    func testNoKidFirstAddingTheFirstOneNeedsTheGate() {
        launch(noProfiles: true)
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["homeStart"].exists, "there is nobody to start for yet")
        XCTAssertFalse(app.textFields["nicknameField"].exists, "the form is behind the gate")
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.textFields["nicknameField"].waitForExistence(timeout: 5))
    }

    func testAWrongGateAnswerDoesNotOpenTheGrownUpScreen() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let answer = gateAnswer()
        for index in 0..<4 {
            let tile = app.buttons["gateChoice-\(index)"]
            if tile.exists, tile.label != "\(answer)" { tile.tap(); break }
        }
        XCTAssertFalse(app.staticTexts["todayTitle"].exists)
        XCTAssertTrue(app.staticTexts["gateTitle"].exists)
    }

    func testCancelingTheGateReturnsHome() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: 5))
        app.buttons["gateCancel"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["todayTitle"].exists)
    }

    /// Guards a bug fix: Cancel on the gate reported a target 21.5 pt tall, though AGENTS.md asks for 44 pt.
    func testCancelOnTheGateIsAFullSizeTarget() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        TapTarget.assertFullTarget(app.buttons["gateCancel"], in: app, picture: "gate") {
            app.buttons["homeStart"].waitForExistence(timeout: 3)
        }
    }

    /// Guards a bug fix: Done on Kids on this device reported a target 24 pt tall.
    func testDoneOnKidsOnThisDeviceIsAFullSizeTarget() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        passGate()
        TapTarget.assertFullTarget(app.buttons["manageDone"], in: app, picture: "kids-on-this-device") {
            app.buttons["homeStart"].waitForExistence(timeout: 3)
        }
    }

    /// The ask: the grown-up side is four tabs, and a report opened from one pushes onto that tab, so Back returns to the
    /// page it came from. The daily plan editor stays a sheet, as the approved plan says.
    func testFourTabsAndPagesPushInsteadOfStackingSheets() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        passGate()
        for name in ["Today", "Progress", "Plan", "Family"] { XCTAssertTrue(app.tabBars.buttons[name].exists, "\(name) tab") }
        openTab("Progress")
        XCTAssertTrue(app.staticTexts["progressTitle"].waitForExistence(timeout: 3))
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.tabBars.buttons["Family"].isHittable, "a pushed page leaves the tab bar usable; a sheet would cover it")
        app.buttons["weeklyDone"].tap()
        XCTAssertTrue(app.staticTexts["progressTitle"].waitForExistence(timeout: 3), "Back returns to the page it came from")
        openTab("Plan")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.tabBars.buttons["Family"].isHittable, "the plan editor is a sheet over the tabs")
        app.buttons["planCancel"].tap()
        XCTAssertTrue(app.staticTexts["planTabTitle"].waitForExistence(timeout: 3))
        openTab("Today")
        app.buttons["open-Maya"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 3))
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 3))
        app.buttons["weeklyDone"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 3), "the kid page is still under the report")
        app.buttons["kidPageBack"].tap()
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 3))
    }

    /// Progress and Plan show one kid at a time, picked with a switcher.
    func testProgressAndPlanShowTheKidPickedWithTheSwitcher() {
        launch(noProfiles: false, extra: ["-uitest-report"])   // Maya has a placement, Leo will not
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        openTab("Progress")
        XCTAssertTrue(app.buttons["switch-Leo"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["summary-Maya"].exists, "Maya is shown first, with her starting page")
        app.buttons["switch-Leo"].tap()
        XCTAssertTrue(app.staticTexts["Placement not done yet"].waitForExistence(timeout: 3), "Leo has no placement yet")
        XCTAssertFalse(app.buttons["summary-Maya"].exists)
        openTab("Plan")
        XCTAssertTrue(app.buttons["rest-Leo"].waitForExistence(timeout: 3), "the pick carries over to the Plan tab")
    }

    /// MDW-132 piece 3: Family's Send feedback is a full-size target that opens the share sheet.
    func testSendFeedbackOpensTheShareSheetFromAFullSizeTarget() {
        launch(noProfiles: false, extra: ["-uitest-report"])
        app.buttons["homeGrownUps"].tap()
        passGate()
        openTab("Family")
        TapTarget.assertFullTarget(app.buttons["sendFeedback"], in: app) { UITestShareSheet.opens(app) }
    }

    /// MDW-100 part 4: the Plan tab draws the plan as the day in clock order, and a saved edit moves it.
    func testPlanTabDrawsTheDayAsATimelineAndAnEditAppearsInIt() {
        launch(noProfiles: false, extra: ["-uitest-misses"])   // Maya has the default plan: reminder 3:30 PM, finish by 7 PM, quiet 9 PM to 7 AM
        app.buttons["homeGrownUps"].tap()
        passGate()
        openTab("Plan")
        XCTAssertTrue(app.descendants(matching: .any)["planStep-0"].waitForExistence(timeout: 3))
        let steps = (0..<4).map { app.descendants(matching: .any)["planStep-\($0)"].label }
        XCTAssertTrue(steps[0].hasSuffix("Quiet hours end, Reminders and alerts can fire again") && steps[0].contains("7:00"), steps[0])
        XCTAssertTrue(steps[1].contains("3:30") && steps[1].contains("Reminder for Maya"), steps[1])
        XCTAssertTrue(steps[2].contains("7:00") && steps[2].contains("Finish by"), steps[2])
        XCTAssertTrue(steps[3].contains("9:00") && steps[3].contains("Quiet hours start"), steps[3])
        XCTAssertFalse(app.descendants(matching: .any)["planReward-line"].exists, "no reward yet, so no reward step")
        XCTAssertTrue(app.buttons["rest-Maya"].exists, "the rest day stays on the Plan tab")
        app.buttons["openPlan"].tap()
        let field = app.textFields["planReward"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap(); field.typeText("A walk")
        app.buttons["planSave"].tap()
        let reward = app.descendants(matching: .any)["planReward-line"]
        XCTAssertTrue(reward.waitForExistence(timeout: 3))
        XCTAssertTrue(reward.label.contains("Reward when done") && reward.label.contains("A walk"), reward.label)
    }

    /// MDW-100 part 4: Family holds each kid's starting check, the voice steps, privacy and Remove.
    func testFamilyHoldsStartingChecksVoiceStepsPrivacyAndRemove() {
        launch(noProfiles: false, extra: ["-uitest-report"])   // Maya has a placement
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        XCTAssertTrue(app.buttons["family-summary-Maya"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["family-summary-Leo"].exists, "Leo has no starting check to open")
        XCTAssertTrue(app.staticTexts["Placement not done yet"].exists, "the words the kid page uses")
        app.buttons["family-summary-Maya"].tap()
        XCTAssertTrue(app.staticTexts["summaryTitle"].waitForExistence(timeout: 3))
        app.buttons["summaryDone"].tap()
        XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 3), "Back returns to Family")
        let voice = app.buttons["voiceHint"]
        XCTAssertFalse(app.descendants(matching: .any)["voiceSteps"].exists)
        XCTAssertEqual(voice.value as? String, "collapsed")
        TapTarget.assertFullTarget(voice, in: app) { app.descendants(matching: .any)["voiceSteps"].waitForExistence(timeout: 3) }
        XCTAssertEqual(voice.value as? String, "expanded")
        voice.tap()
        XCTAssertTrue(app.descendants(matching: .any)["voiceSteps"].waitForNonExistence(timeout: 3), "the steps close again")
        XCTAssertTrue(app.descendants(matching: .any)["privacyNote"].exists)
        app.buttons["family-remove-Leo"].tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["family-open-Leo"].exists, "Cancel keeps Leo")
        app.buttons["family-remove-Leo"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["family-open-Leo"].waitForNonExistence(timeout: 3), "Remove deletes Leo from Family")
        XCTAssertTrue(app.buttons["family-open-Maya"].exists)
    }

    /// The timeline's times read whole at the largest size the grown-up pages allow.
    func testTimelineTimesReadWholeAtTheLargestTextSize() {
        launch(noProfiles: false, extra: ["-uitest-misses", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["homeGrownUps"].tap()
        passGate()
        openTab("Plan")
        for step in 0..<4 {
            let row = app.descendants(matching: .any)["planStep-\(step)"]
            XCTAssertTrue(row.waitForExistence(timeout: 3))
            scrollOnScreen(row)
            let lines = ScreenText.lines(in: row, of: app)
            XCTAssertTrue(lines.contains { $0.range(of: #"^\W*\d{1,2}:\d\d\s?[AP]M$"#, options: .regularExpression) != nil }, "a time on its own whole line: \(lines)")
        }
    }

    /// Guards a review finding: removing a kid cleared only the current tab, and a page for that kid open in another tab
    /// became an empty page with no Back.
    func testRemovingAKidLeavesNoEmptyPageInAnotherTab() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        openTab("Today")
        app.buttons["open-Leo"].tap()
        XCTAssertTrue(app.staticTexts["kidPageTitle"].waitForExistence(timeout: 3))
        openTab("Family")
        app.buttons["family-open-Leo"].tap()
        XCTAssertTrue(app.buttons["remove-Leo"].waitForExistence(timeout: 3))
        app.buttons["remove-Leo"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 3), "Family is back on its first page")
        openTab("Today")
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 3), "Today is back on its first page, not an empty one")
        XCTAssertFalse(app.buttons["open-Leo"].exists)
    }

    func testThreeKidsIsTheMaximumAndTheKidCanPickWhoIsPlaying() {
        launch(noProfiles: false)   // Maya is already there
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        addKid("Ana")
        XCTAssertTrue(app.staticTexts["profilesFull"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["addKid"].exists, "no fourth kid")
        app.buttons["manageDone"].tap()
        for name in ["Maya", "Leo", "Ana"] { XCTAssertTrue(app.buttons["profile-\(name)"].waitForExistence(timeout: 3), name) }
        app.buttons["profile-Leo"].tap()
        XCTAssertEqual(app.buttons["profile-Leo"].value as? String, "selected")
        XCTAssertNotEqual(app.buttons["profile-Maya"].value as? String, "selected")
        app.buttons["homePlacement"].tap()
        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5), "the picked kid, new here, starts with placement")
        app.terminate()
        launch(noProfiles: false)
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "Maya already has progress and goes straight to today")
    }

    /// Every kid face on the home row must be a whole 44 pt tap target, however long the nickname.
    func testHomeKidRowFacesAreWholeTapTargets() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-kids"]
        app.launch()
        for name in ["Maya", "Leo", "Aaliyah-Rose"] {
            let chip = app.buttons["profile-\(name)"]
            XCTAssertTrue(chip.waitForExistence(timeout: 5), name)
            TapTarget.assertFullFrame(chip, in: app)
        }
        app.buttons["profile-Leo"].tap()
        XCTAssertEqual(app.buttons["profile-Leo"].value as? String, "selected")
        XCTAssertEqual(app.staticTexts["hiName"].label, "Hi, Leo!", "the greeting follows the picked face")
    }

    func testRemovingAKidFreesASlot() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        // Remove is on the kid's own page. Canceling the confirmation keeps the kid.
        openTab("Today")
        app.buttons["open-Leo"].tap()
        XCTAssertTrue(app.buttons["remove-Leo"].waitForExistence(timeout: 3))
        app.buttons["remove-Leo"].tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["remove-Leo"].exists)
        // Confirming removes the kid, closes the page and frees the slot.
        app.buttons["remove-Leo"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["todayTitle"].waitForExistence(timeout: 3), "back on the tab's first page")
        XCTAssertFalse(app.buttons["open-Leo"].exists)
        openTab("Family")
        XCTAssertTrue(app.buttons["addKid"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["family-open-Leo"].exists)
    }

    /// Guards a bug fix: at the largest text size on an iPhone SE the kid row read "M…" and broke a word across lines.
    /// Each kid is now one row that opens the kid's page; its name and status read whole and it stays a 44 pt target.
    func testAtTheLargestTextSizeEachKidRowReadsWhole() {
        continueAfterFailure = false
        app = XCUIApplication()
        // The largest system text size; the grown-up screens cap it at their own largest allowed size.
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Maria Guadalupe")   // wider than one line at this size on an iPhone SE
        openTab("Today")
        for name in ["Maya", "Maria Guadalupe"] {
            let open = app.buttons["open-\(name)"]
            scrollOnScreen(open)
            let words = ScreenText.lines(in: open, of: app).joined(separator: " ")
            XCTAssertTrue(words.contains(name), "the whole nickname shows: \(words)")
            XCTAssertGreaterThanOrEqual(open.frame.width, 44 - 0.001, open.identifier)
            XCTAssertGreaterThanOrEqual(open.frame.height, 44 - 0.001, open.identifier)
        }
    }

    /// Drags the page until `element` is wholly inside what the screen shows of it: its scroll view below the bar, cut at
    /// the tab bar, which floats over the page's end. Each drag holds before letting go, so it stops without a flick, and is
    /// as long as the distance that centres the element: one slow swipe carried a Plan row's top 110 to 130 pt above the
    /// screen on an iPhone SE.
    func scrollOnScreen(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let scroll = app.scrollViews.containing(.any, identifier: element.identifier).firstMatch
        let tabBar = app.tabBars.firstMatch
        func shown() -> CGRect {
            let area = scroll.frame.intersection(app.windows.firstMatch.frame)
            guard tabBar.exists else { return area }
            return CGRect(x: area.minX, y: area.minY, width: area.width, height: min(area.maxY, tabBar.frame.minY) - area.minY)
        }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<6 where !shown().contains(element.frame) {
            let area = shown()
            // Positive drags the page up. Capped so both ends of the drag stay inside the area, away from both bars.
            let distance = max(-area.height * 0.6, min(area.height * 0.6, element.frame.midY - area.midY))
            origin.withOffset(CGVector(dx: area.midX, dy: area.midY + distance / 2))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: area.midX, dy: area.midY - distance / 2)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertTrue(shown().contains(element.frame), "\(element.identifier) fits inside the page the screen shows: \(element.frame) in \(shown())",
                      file: file, line: line)
    }

    func testThreeWrongGateAnswersLockTheGateForAMoment() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        for _ in 0..<3 {
            let answer = gateAnswer()
            let index = (0..<4).first { app.buttons["gateChoice-\($0)"].label != "\(answer)" } ?? 0
            app.buttons["gateChoice-\(index)"].tap()
        }
        XCTAssertTrue(app.staticTexts["gateLocked"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["gateChoice-0"].isEnabled)
    }

    /// Review screenshots of the gate, the grown-up screen and the picker. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureProfileScreensForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        launch(noProfiles: false)
        shot("p1-home-one-kid")
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5)); shot("p2-gate")
        passGate(); shot("p3-manage")
        addKid("Leo"); shot("p4-manage-two")
        app.buttons["manageDone"].tap()
        XCTAssertTrue(app.buttons["profile-Leo"].waitForExistence(timeout: 3)); shot("p5-picker")
    }
}
