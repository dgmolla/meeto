import XCTest

/// A fresh install goes from launch to the meadow with no dead ends.
final class OnboardingUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(reset: Bool = true, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = (reset ? ["-uitest-reset", "-uitest-noprofiles"] : []) + ["-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
    }

    func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { return }
        Thread.sleep(forTimeInterval: 0.7)   // picture only: lets a chip finish its press fade so the shot shows its resting colour
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    func testFreshInstallWalksFromWelcomeToTheMeadow() {
        launch()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["welcomeLine"].exists)
        XCTAssertFalse(app.buttons["homeGrownUps"].exists, "no hidden button to hunt for")
        shot("1-welcome")
        app.buttons["welcomeStart"].tap()

        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5), "the parental gate stays")
        shot("2-gate")
        // A wrong answer is still a gate: it gives a new question and does not open the form.
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        let right = nums[0] * nums[1]
        if let wrong = (0..<4).map({ app.buttons["gateChoice-\($0)"] }).first(where: { $0.label != "\(right)" }) { wrong.tap() }
        XCTAssertFalse(app.textFields["nicknameField"].exists)
        FirstRun.passGate(app)

        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        shot("3-form")
        // An empty nickname asks again, kindly.
        app.buttons["formSave"].tap()
        XCTAssertTrue(app.staticTexts["formError"].waitForExistence(timeout: 3))
        TypedText.enter("Leo", into: field)
        // Age is one tap on a number (Round 3), not a stepper: 7 starts chosen, and a tap moves the choice.
        XCTAssertTrue(app.buttons["age-7"].isSelected)
        app.buttons["age-8"].tap()
        XCTAssertTrue(app.buttons["age-8"].isSelected)
        XCTAssertFalse(app.buttons["age-7"].isSelected)
        app.buttons["age-6"].tap()
        XCTAssertTrue(app.buttons["age-6"].isSelected)
        shot("4-form-filled")
        app.buttons["formSave"].tap()

        XCTAssertTrue(app.staticTexts["handoffTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["handoffTitle"].label, "Pass the phone to Leo")
        shot("5-handoff")
        app.buttons["handoffReady"].tap()

        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5))
        shot("6-placement")
        app.buttons["placementStart"].tap()
        for _ in 0..<30 where !app.staticTexts["placementDoneTitle"].exists {
            if app.staticTexts["equation"].waitForExistence(timeout: 2), let answer = ProblemReader.answer(app) {
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["placementDoneTitle"].waitForExistence(timeout: 5))
        app.buttons["placementDone"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "the flow lands on the meadow with the next lesson")
        XCTAssertEqual(app.staticTexts["hiName"].label, "Hi, Leo!")
        shot("7-meadow")
    }

    func testCancellingTheGateGoesBackToTheWelcome() {
        launch()
        app.buttons["welcomeStart"].tap()
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: 5))
        app.buttons["gateCancel"].tap()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 3))
    }

    /// Guards a bug fix: Back on the first kid's form reported a target 21.5 pt tall (AGENTS.md: every tap target is at least 44 pt).
    func testBackOnTheFirstKidFormIsAFullSizeTarget() {
        launch()
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        TapTarget.assertFullTarget(app.buttons["formBack"], in: app, picture: "first-kid-form") {
            app.buttons["welcomeStart"].waitForExistence(timeout: 3)
        }
    }

    /// Guards a bug fix: at the smallest text size Back on the first kid's form reported a target 38.5 pt wide.
    func testBackOnTheFirstKidFormIsAFullSizeTargetAtTheSmallestTextSize() {
        launch(extra: TapTarget.smallestTextSize)
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        TapTarget.assertFullFrame(app.buttons["formBack"], in: app, picture: "first-kid-form-smallest-text")
    }

    func testAKidAddedButNotPlacedGoesStraightToThePlacementButtonOnTheNextLaunch() {
        launch()
        FirstRun.addFirstKid(app, name: "Leo")
        app.terminate()
        launch(reset: false)
        XCTAssertTrue(app.buttons["homePlacement"].waitForExistence(timeout: 5), "no welcome again, and no dead end")
        XCTAssertFalse(app.buttons["welcomeStart"].exists)
        XCTAssertFalse(app.buttons["homeStart"].exists, "no lesson and no invented progress before placement")
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.exists)
    }

    func testNothingOnTheFirstRunScreensSaysGrownUpsOnlyToTheKid() {
        launch()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        for label in app.staticTexts.allElementsBoundByIndex.map(\.label) {
            XCTAssertFalse(label.lowercased().contains("grown-ups only"), label)
            XCTAssertFalse(label.contains("Could not"), label)
        }
    }
}
