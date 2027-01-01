import XCTest

/// MDW-186 piece 3: iCloud sync is a grown-up's choice behind the gate and starts off, says in words what it does, and
/// can be removed. A simulator has no iCloud account, so the tests that turn it on launch with `-uitest-familysync`,
/// which connects a stand-in that carries nothing anywhere, except the one about that missing account, which runs the real sync.
final class FamilySyncSwitchUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(noProfiles: Bool = false, standIn: Bool = false, accountLost: Bool = false, largestText: Bool = false) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
            + (noProfiles ? ["-uitest-noprofiles"] : []) + (standIn ? ["-uitest-familysync"] : []) + (accountLost ? ["-uitest-accountlost"] : [])
            + (largestText ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
    }

    func openFamily() {
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.tabBars.buttons["Family"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Family"].tap()
    }

    /// Drags the Family page until the element is wholly above the tab bar.
    func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier)
        TapTarget.scrollOnScreen(element, coveredBy: app.tabBars.firstMatch, in: app)
    }

    func tapSwitch() {
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    func turnOn() {
        tapSwitch()
        Shown.waitForValue("1", of: app.switches["icloudSwitch"], "the tap turned sync on")
    }

    func testTheICloudSwitchIsOffWithAPlainStatusAndNoRemoveRowUntilAGrownUpTurnsItOn() {
        launch()
        openFamily()
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "sync starts off")
        // On iOS 16 the switch stays off and the line says why; the iOS 17 line would claim a choice the phone cannot make.
        if #available(iOS 17, *) {
            XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Off. Kids stay on this device only.")
        } else {
            XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Needs iOS 17 or later. Kids stay on this device only.")
        }
        XCTAssertFalse(app.buttons["icloudRemove"].exists, "there is no iCloud copy to remove while sync is off")
    }

    func testTurningSyncOnShowsItsStatusAndTheRemoveRowAndTheCopyThatSaidOnThisDeviceNowSaysICloud() {
        launch(standIn: true)
        openFamily()
        turnOn()
        XCTAssertTrue(app.staticTexts["icloudStatus"].label.hasPrefix("On. Last checked"), app.staticTexts["icloudStatus"].label)
        XCTAssertTrue(app.buttons["icloudRemove"].exists)
        app.swipeDown(velocity: .fast)
        XCTAssertEqual(app.staticTexts["kidsFooter"].label, "Only a nickname, an age guess, progress and the plan, with any reward you write, are kept, on this device and in your iCloud.")
        app.buttons["family-remove-Maya"].tap()
        // The words are longer than the 128 characters an identifier query allows, so they are matched by predicate.
        let warning = "Their progress and streak will be deleted on this device, in iCloud and on every device in your family, including grown-ups you invited. This cannot be undone."
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label == %@", warning)).firstMatch.waitForExistence(timeout: 3))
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

    func testTheFirstRunFormOffersThisFamilyAlreadyUsesMeadowBehindTheGateAndAPressTurnsSyncOn() {
        launch(noProfiles: true, standIn: true)
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["familyAlreadyUses"].exists, "the link is for a grown-up, so it is not on the kid's welcome")
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let link = app.buttons["familyAlreadyUses"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        TapTarget.scrollOnScreen(link, coveredBy: app.buttons["formSave"], in: app)
        TapTarget.assertFullFrame(link, in: app, picture: "familyAlreadyUses")
        link.tap()
        XCTAssertTrue(app.staticTexts["familyAlreadyUsesStatus"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["familyAlreadyUsesStatus"].label.hasPrefix("On."))
        XCTAssertTrue(app.staticTexts["Only a nickname, an age guess, progress and the plan, with any reward you write, are kept, on this device and in your iCloud."].exists, "the first-run note names what sync keeps")
    }

    func testTheFirstRunLinkAtTheLargestTextSizeKeepsAFullSizeTarget() {
        launch(noProfiles: true, largestText: true)
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let link = app.buttons["familyAlreadyUses"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        TapTarget.assertFullFrame(link, in: app)
    }

    /// The captain's ruling on MDW-266: an iCloud sign-out or account switch turns sync off. The stand-in reports the account gone
    /// as CloudKit does; the CKSyncEngine event itself is only seen on real devices.
    func testSyncTurnsItselfOffWhenTheAppleAccountIsGoneAndSaysWhy() {
        launch(standIn: true, accountLost: true)
        openFamily()
        // Not turnOn(): the stand-in loses the account 1.5 s after sync connects, and on GitHub's macOS runners the switch was
        // read about 1.9 s after the tap, already off. The sign-in line below can only follow a connect, so it shows the tap
        // turned sync on.
        tapSwitch()
        let status = app.staticTexts["icloudStatus"]
        let gone = NSPredicate(format: "label == %@", "Sign in to iCloud in the Settings app to sync.")
        expectation(for: gone, evaluatedWith: status)
        waitForExpectations(timeout: 8)
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0")
        XCTAssertFalse(app.buttons["icloudRemove"].exists, "no iCloud copy is managed once the account is gone")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["family-open-Maya"].exists, "the kid stays on this device")
    }

    /// A grown-up who turned sync on with no Apple Account was told it was on and checked: the sync engine still says its first
    /// fetch finished after that fetch failed for want of an account. This turns on the real iCloud sync, which on a new
    /// simulator (AGENTS.md, Build and test) has no Apple Account and reaches no iCloud server, and from iOS 26.5 reads the line
    /// once the first fetch is over; below that, where iOS 26.2's engine made no first fetch, it reads the account check's line.
    /// It needs a build that carries the iCloud entitlement: built with `CODE_SIGNING_ALLOWED=NO`, the app has none, and
    /// CloudKit stops it at the switch tap.
    func testWithNoAppleAccountTheStatusStillAsksToSignInOnceTheFirstFetchIsOver() {
        launch()
        openFamily()
        turnOn()
        let status = app.staticTexts["icloudStatus"]
        if #available(iOS 26.5, *) {
            XCTAssertTrue(app.descendants(matching: .any)["icloudFetchesDone"].waitForExistence(timeout: 30), "the first fetch finished")
        } else {
            // On iOS 26.2 the sync engine logged that it skipped the account update and made no fetch in 30 s, so no fetch ends
            // and the line is the account check's. The fetch was seen on iOS 26.5, within a second on GitHub's runners.
            expectation(for: NSPredicate(format: "label == %@", "Sign in to iCloud in the Settings app to sync."), evaluatedWith: status)
            waitForExpectations(timeout: 30)
        }
        XCTAssertEqual(status.label, "Sign in to iCloud in the Settings app to sync.")
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "1", "sync stays on, to start once a grown-up signs in")
        reveal(app.staticTexts["icloudStatus"])
        TapTarget.save(app, "no-account-icloud-section")
        // Off discards the sync engine's saved state, so the next run starts its first fetch from nothing too.
        app.switches["icloudSwitch"].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }
}
