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
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["homeStart"].exists, "there is nobody to start for yet")
        app.buttons["homeGrownUps"].tap()
        passGate()
        addKid("Leo")
        app.buttons["manageDone"].tap()
        XCTAssertTrue(app.staticTexts["hiName"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["hiName"].label, "Hi, Leo!")
        XCTAssertTrue(app.buttons["homePlacement"].exists, "a new kid starts with let's see where you are")
        XCTAssertFalse(app.buttons["homeStart"].exists, "no lesson before placement, and no invented progress")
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
