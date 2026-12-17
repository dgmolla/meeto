import XCTest

/// The first-run flow, as a grown-up would walk it: Welcome, the gate, the first kid, "Pass the phone".
enum FirstRun {
    /// Answers the parental gate the way a grown-up works it out.
    static func passGate(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let nums = app.staticTexts["gateQuestion"].label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        app.buttons["\(nums[0] * nums[1])"].tap()
    }

    /// From a fresh install (`-uitest-reset -uitest-noprofiles`) to the placement intro for `name`.
    static func addFirstKid(_ app: XCUIApplication, name: String) {
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        passGate(app)
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        TypedText.enter(name, into: field)
        app.buttons["formSave"].tap()
        XCTAssertTrue(app.staticTexts["handoffTitle"].waitForExistence(timeout: 5))
        app.buttons["handoffReady"].tap()
        XCTAssertTrue(app.staticTexts["placementTitle"].waitForExistence(timeout: 5))
    }
}
