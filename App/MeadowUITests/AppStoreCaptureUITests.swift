import XCTest

/// The day every frame shows, whatever day the capture runs: a Saturday, so the week strips run Sunday to Saturday
/// and the kid page has no Sunday report row. Each test writes it to `day.txt` beside its frames, and `compose.sh`
/// puts it in the iPad status bar, which the simulator's override cannot date.
private let appStoreDay = "2027-01-09"

/// Raw screens for the App Store set, one PNG per frame (`f1`... `f8`). Skipped unless MEADOW_SCREENSHOT_DIR is
/// set, so the gate and CI never run them. `scripts/app-store/compose.sh` lays them over the meadow.
/// The lesson frames and the grown-up frames are two tests because each reads its own launch state.
extension SessionFlowTests {
    func testCaptureAppStoreLessonFramesForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        try appStoreDay.write(toFile: "\(dir)/day.txt", atomically: true, encoding: .utf8)
        app.terminate()
        app.launchArguments += ["-uitest-clock-day", appStoreDay]
        app.launch()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1); shot("f3")
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.staticTexts["equation"].waitForExistence(timeout: 3))
        answerCorrectly()
        XCTAssertTrue(app.buttons["walkNext"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1); shot("f8")
        while app.buttons["walkNext"].exists { app.buttons["walkNext"].tap() }
        XCTAssertTrue(app.buttons["teachDone"].waitForExistence(timeout: 3))
        app.buttons["teachDone"].tap()
        XCTAssertTrue(app.buttons["hintButton"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1); shot("f1")
        answerWrong()
        XCTAssertTrue(app.otherElements["tutorSheet"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1); shot("f2")
        app.buttons["tutorReply-0"].tap(); app.buttons["tutorReply-0"].tap()
        XCTAssertTrue(app.buttons["walkNext"].waitForExistence(timeout: 3))
        while app.buttons["walkNext"].exists { app.buttons["walkNext"].tap() }
        app.buttons["tutorReply-0"].tap()
        var count = 0
        while !app.staticTexts["doneTitle"].exists && count < 40 { count += 1; answerCorrectly() }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1.5); shot("f4")
    }
}

extension ParentLoopUITests {
    func testCaptureAppStoreGrownUpFramesForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { throw XCTSkip("no screenshot dir") }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        try appStoreDay.write(toFile: "\(dir)/day.txt", atomically: true, encoding: .utf8)
        launch(hour: 10, extra: ["-uitest-report", "-uitest-clock-day", appStoreDay])
        openMayaPage()
        setUpPlan(reward: "A story")
        app.buttons["openPlan"].tap()
        XCTAssertTrue(app.staticTexts["planTitle"].waitForExistence(timeout: 5)); shot("f7")
        app.buttons["planCancel"].tap()
        app.buttons["openWeekly"].tap()
        XCTAssertTrue(app.staticTexts["weeklyTitle"].waitForExistence(timeout: 5)); shot("f6")
        launch(hour: 10, extra: ["-uitest-clock-day", appStoreDay])
        openMayaPage(); setUpPlan(reward: "A story")
        app.buttons["kidPageBack"].tap(); app.buttons["manageDone"].tap()
        finishTheDay()
        openMayaPage()
        XCTAssertTrue(app.staticTexts["loopDone"].waitForExistence(timeout: 5)); shot("f5")
    }
}
