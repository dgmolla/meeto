import XCTest

/// MDW-186 piece 3: iCloud sync is a grown-up's choice behind the gate and starts off, and the first-run form offers
/// "This family already uses Meadow". These tests never turn sync on: a simulator has no iCloud account for it to reach.
final class FamilySyncSwitchUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(noProfiles: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + (noProfiles ? ["-uitest-noprofiles"] : [])
        app.launch()
    }

    func testTheICloudSwitchIsOffWithAPlainStatusAndNoRemoveRowUntilAGrownUpTurnsItOn() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.tabBars.buttons["Family"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Family"].tap()
        let toggle = app.switches["icloudSwitch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0", "sync starts off")
        XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Off. Kids stay on this device only.")
        XCTAssertFalse(app.buttons["icloudRemove"].exists, "there is no iCloud copy to remove while sync is off")
    }

    func testTheFirstRunFormOffersThisFamilyAlreadyUsesMeadowBehindTheGate() {
        launch(noProfiles: true)
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["familyAlreadyUses"].exists, "the link is for a grown-up, so it is not on the kid's welcome")
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let link = app.buttons["familyAlreadyUses"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        // Checked by frame only: pressing it would turn iCloud sync on, which a simulator has no account for.
        TapTarget.assertFullFrame(link, in: app, picture: "familyAlreadyUses")
    }
}
