import XCTest

/// MDW-186 piece 3: iCloud sync is a grown-up's choice behind the gate and starts off, says in words what it does, and
/// can be removed. A simulator has no iCloud account, so the tests that turn it on launch with `-uitest-familysync`,
/// which connects a stand-in that carries nothing anywhere.
final class FamilySyncSwitchUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(noProfiles: Bool = false, standIn: Bool = false, largestText: Bool = false) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
            + (noProfiles ? ["-uitest-noprofiles"] : []) + (standIn ? ["-uitest-familysync"] : [])
            + (largestText ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
    }

    func openFamily() {
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.tabBars.buttons["Family"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Family"].tap()
    }

    /// Swipes the page up until the element is on screen above the tab bar.
    func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier)
        var tries = 0
        while !element.isHittable || element.frame.maxY > app.tabBars.firstMatch.frame.minY, tries < 8 {
            app.swipeUp(velocity: .slow); tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element.identifier) can be reached")
    }

    func turnOn() {
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
    }

    func testTheICloudSwitchIsOffWithAPlainStatusAndNoRemoveRowUntilAGrownUpTurnsItOn() {
        launch()
        openFamily()
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "sync starts off")
        XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Off. Kids stay on this device only.")
        XCTAssertFalse(app.buttons["icloudRemove"].exists, "there is no iCloud copy to remove while sync is off")
    }

    func testTurningSyncOnShowsItsStatusAndTheRemoveRowAndTheCopyThatSaidOnThisDeviceNowSaysICloud() {
        launch(standIn: true)
        openFamily()
        turnOn()
        XCTAssertTrue(app.staticTexts["icloudStatus"].label.hasPrefix("On. Last checked"), app.staticTexts["icloudStatus"].label)
        XCTAssertTrue(app.buttons["icloudRemove"].exists)
        app.swipeDown(velocity: .fast)
        XCTAssertEqual(app.staticTexts["kidsFooter"].label, "Only a nickname and an age guess are kept, on this device and in your iCloud.")
        app.buttons["family-remove-Maya"].tap()
        XCTAssertTrue(app.alerts.staticTexts["Their progress and streak will be deleted on this device, your other devices and your iCloud. This cannot be undone."].waitForExistence(timeout: 3))
        app.alerts.buttons["Cancel"].tap()
    }

    func testRemovingMeadowsCopyTurnsSyncOffAndKeepsTheKid() {
        launch(standIn: true)
        openFamily()
        turnOn()
        let remove = app.buttons["icloudRemove"]
        reveal(remove)
        remove.tap()
        XCTAssertTrue(app.alerts["Remove Meadow's copy from iCloud?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["icloudStatus"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Off. Kids stay on this device only.")
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0")
        XCTAssertFalse(app.buttons["icloudRemove"].exists)
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["family-open-Maya"].exists, "the kid stays on this device")
    }

    /// At the system's largest text the new group still reaches its switch, its status words and its remove row at 44 pt.
    func testTheICloudGroupAtTheLargestTextSizeKeepsFullSizeTargets() {
        launch(standIn: true, largestText: true)
        openFamily()
        turnOn()
        let remove = app.buttons["icloudRemove"]
        reveal(remove)
        TapTarget.assertFullFrame(remove, in: app, picture: "icloud-largest-text")
        XCTAssertGreaterThanOrEqual(app.switches["icloudSwitch"].frame.height, 44 - 0.001)
        XCTAssertTrue(app.staticTexts["icloudStatus"].label.hasPrefix("On."))
    }

    func testTheFirstRunFormOffersThisFamilyAlreadyUsesMeadowBehindTheGateAndAPressTurnsSyncOnOnce() {
        launch(noProfiles: true, standIn: true)
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["familyAlreadyUses"].exists, "the link is for a grown-up, so it is not on the kid's welcome")
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let link = app.buttons["familyAlreadyUses"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        var tries = 0
        while !link.isHittable, tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        TapTarget.assertFullFrame(link, in: app, picture: "familyAlreadyUses")
        link.tap()
        XCTAssertTrue(app.staticTexts["familyAlreadyUsesStatus"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["familyAlreadyUsesStatus"].label.hasPrefix("On."))
        link.tap()
        XCTAssertTrue(app.staticTexts["familyAlreadyUsesStatus"].exists, "a second press changes nothing")
    }

    func testTheFirstRunLinkAtTheLargestTextSizeKeepsAFullSizeTarget() {
        launch(noProfiles: true, largestText: true)
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let link = app.buttons["familyAlreadyUses"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        TapTarget.assertFullFrame(link, in: app)
    }
}
