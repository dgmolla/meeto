import XCTest

/// Up to three local kids, added and removed only behind the parental gate.
final class ProfilesTests: XCTestCase {
    var app: XCUIApplication!

    func launch(noProfiles: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + (noProfiles ? ["-uitest-noprofiles"] : [])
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
        XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 5), "the right answer opens the grown-up screen")
    }

    func addKid(_ name: String) {
        XCTAssertTrue(app.buttons["addKid"].waitForExistence(timeout: 3))
        app.buttons["addKid"].tap()
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText(name)
        app.buttons["saveProfile"].tap()
        XCTAssertTrue(app.buttons["remove-\(name)"].waitForExistence(timeout: 3), "\(name) was added")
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
        XCTAssertFalse(app.staticTexts["manageTitle"].exists)
        XCTAssertTrue(app.staticTexts["gateTitle"].exists)
    }

    func testCancelingTheGateReturnsHome() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: 5))
        app.buttons["gateCancel"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["manageTitle"].exists)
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

    /// The captain's "fix the kid row": the home row of kid chips had been squashed into uneven slivers. Each chip must be
    /// a full tap target and wide enough for its nickname, including a long one.
    func testHomeKidRowChipsAreWholeTapTargets() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-kids"]
        app.launch()
        for name in ["Maya", "Leo", "Aaliyah-Rose"] {
            let chip = app.buttons["profile-\(name)"]
            XCTAssertTrue(chip.waitForExistence(timeout: 5), name)
            XCTAssertGreaterThanOrEqual(chip.frame.height, 44, "\(name) is at least 44 pt tall")
            XCTAssertGreaterThanOrEqual(chip.frame.width, 64, "\(name) is at least 64 pt wide")
        }
        XCTAssertGreaterThan(app.buttons["profile-Aaliyah-Rose"].frame.width, app.buttons["profile-Leo"].frame.width, "a longer nickname gets a wider chip")
        app.buttons["profile-Leo"].tap()
        XCTAssertEqual(app.buttons["profile-Leo"].value as? String, "selected")
    }

    func testRemovingAKidFreesASlot() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        // Canceling the confirmation keeps the kid.
        app.buttons["remove-Leo"].tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["remove-Leo"].exists)
        // Confirming removes the kid and frees the slot.
        app.buttons["remove-Leo"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertFalse(app.buttons["remove-Leo"].exists)
        XCTAssertTrue(app.buttons["addKid"].exists)
    }

    /// Guards a bug fix: at the largest text size on an iPhone SE the kid row read "M…" and broke Remove into "Remo" and "ve".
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
        for name in ["Maya", "Maria Guadalupe"] {
            let label = app.staticTexts["name-\(name)"], remove = app.buttons["remove-\(name)"], open = app.buttons["open-\(name)"]
            scrollOnScreen([label, remove, open])
            XCTAssertEqual(ScreenText.lines(in: label, of: app).joined(separator: " "), name, "the whole nickname shows")
            XCTAssertEqual(ScreenText.lines(in: remove, of: app), ["Remove"], "Remove reads as one word on one line")
            for target in [remove, open] {
                // Frames read after scrolling on a 3x screen can come back as 43.999…; a thousandth of a point is not a smaller target.
                XCTAssertGreaterThanOrEqual(target.frame.width, 44 - 0.001, target.identifier)
                XCTAssertGreaterThanOrEqual(target.frame.height, 44 - 0.001, target.identifier)
            }
        }
    }

    /// Drags the page until every element is wholly inside the scrolling area.
    func scrollOnScreen(_ elements: [XCUIElement]) {
        let visible = app.scrollViews.firstMatch.frame
        func shown() -> Bool { elements.allSatisfy { visible.contains($0.frame) } }
        for _ in 0..<12 where !shown() {
            let below = elements.contains { $0.frame.maxY > visible.maxY }
            let (from, to) = below ? (0.7, 0.45) : (0.45, 0.7)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        XCTAssertTrue(shown(), "the row fits inside the scrolling area")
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
