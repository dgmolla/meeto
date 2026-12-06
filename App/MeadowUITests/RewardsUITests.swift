import XCTest

/// Rewards come only at the close: a sticker, a flower that grew because the day was finished, and the streak.
final class RewardsUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
        app.launch()
    }

    func correctAnswer() -> Int? {
        ProblemReader.answer(app)
    }

    func playToTheClose() {
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkNext"].exists { app.buttons["walkNext"].tap(); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                XCTAssertFalse(app.staticTexts["stickerEarned"].exists, "no sticker or flower inside the session")
                guard let answer = correctAnswer() else { return XCTFail("no problem on screen") }
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else {
                    let tile = app.buttons["\(answer)"]
                    XCTAssertTrue(tile.waitForExistence(timeout: 3)); tile.tap()
                }
            }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
    }

    func testTheCloseShowsAStickerAGrowingFlowerTheStreakAndTheWeek() {
        playToTheClose()
        XCTAssertTrue(app.staticTexts["streakLabel"].label.contains("1 day"))
        XCTAssertTrue(app.otherElements["weekStrip"].exists || app.staticTexts["weekStrip"].exists, "the week strip")
        XCTAssertEqual(app.staticTexts["flowerCaption"].label, "Your flower grew today")
        XCTAssertTrue(app.otherElements["stickerEarned"].exists || app.images["stickerEarned"].exists || app.staticTexts["stickerEarned"].exists, "a sticker")
        XCTAssertFalse(app.staticTexts["parentSentence"].exists, "the grown-up sentence is not on the kid's screen")
        XCTAssertTrue(app.buttons["meadowButton"].isHittable)
    }

    func testAGrownUpCanGiveARestDayBehindTheGate() {
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
        XCTAssertTrue(app.buttons["open-Maya"].waitForExistence(timeout: 5))
        app.buttons["open-Maya"].tap()
        XCTAssertTrue(app.buttons["rest-Maya"].waitForExistence(timeout: 5))
        app.buttons["rest-Maya"].tap()
        XCTAssertTrue(app.staticTexts["restGranted-Maya"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["rest-Maya"].exists)
    }

    /// The Done screen after a day that blooms the flower: the meadow shows the earlier blooms, and the card keeps its parts.
    func testTheDoneScreenOfABloomDayKeepsItsParts() {
        app.terminate()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-blooms"]
        app.launch()
        playToTheClose()
        XCTAssertEqual(app.staticTexts["flowerCaption"].label, "Your flower bloomed!")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'A flower in bloom'")).firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["meadowButton"].isHittable)
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            sleep(2)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/done-bloom.png"))
        }
    }

    /// Review screenshots. Skipped unless MEADOW_SCREENSHOT_DIR is set.
    func testCaptureCloseForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        playToTheClose()
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/rw1-close.png"))
    }
}
