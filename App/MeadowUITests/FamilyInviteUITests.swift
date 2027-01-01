import XCTest

/// MDW-186 piece 4: a grown-up on another Apple Account joins a family from an invite behind the gate, a family's owner finds
/// the invite row, and a joined grown-up can leave with the kids kept. A simulator has no iCloud account and cannot open a
/// share link, so these launch with `-uitest-familysync -uitest-familyinvite`: a stand-in invite and sync that carry nothing.
/// Apple's share sheet and a real second account are covered only on real devices.
final class FamilyInviteUITests: XCTestCase {
    var app: XCUIApplication!
    /// How long a test waits for the app's first screen after launch. On a GitHub runner the app still showed its blank launch screen
    /// 28 s after launch, well after XCTest had found it idle, so a 5 s wait for the meadow or the invite's gate failed the test.
    let firstScreen: TimeInterval = 60

    func launch(invite: Bool, sync: Bool = true, joinFails: Bool = false, noInvites: Bool = false) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
            + (sync ? ["-uitest-familysync"] : []) + (invite ? ["-uitest-familyinvite"] : []) + (joinFails ? ["-uitest-joinfails"] : [])
            + (noInvites ? ["-uitest-noinvites"] : [])
        app.launch()
    }

    func openFamily() {
        // The wait for an alert to close is here, not after Join in joinTheFamily, because a failed join opens a second alert.
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 20), "no alert covers the meadow")
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: firstScreen), "the meadow is drawn")
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.tabBars.buttons["Family"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Family"].tap()
    }

    func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier)
        TapTarget.scrollOnScreen(element, coveredBy: app.tabBars.firstMatch, in: app)
    }

    func turnOn() {
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        Shown.waitForValue("1", of: toggle, "the tap turned sync on")
    }

    /// Taps an alert's button and waits for the alert to close, so the next tap cannot land on it while it is still closing, as the
    /// Grown-ups tap landed on a closing gate on a GitHub runner.
    func answer(_ button: String) {
        app.alerts.buttons[button].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 20), "\(button) closes the alert")
    }

    func joinTheFamily() {
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: firstScreen))
        TapTarget.save(app, "invite-gate")
        FirstRun.passGate(app)
        XCTAssertTrue(app.alerts["Join this family?"].waitForExistence(timeout: 5))
        TapTarget.save(app, "invite-join-alert")
        app.alerts.buttons["Join"].tap()
    }

    func testAnOwnerWithSyncOnSeesAnInviteRowAndWithSyncOffDoesNot() {
        launch(invite: false)
        openFamily()
        XCTAssertFalse(app.buttons["familyInvite"].exists, "sync is off, so nothing is shared")
        turnOn()
        let row = app.buttons["familyInvite"]
        reveal(row)
        TapTarget.assertFullFrame(row, in: app, picture: "family-invite-row")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
    }

    func testAnInviteAsksAGrownUpFirstAndCancellingJoinsNothing() {
        launch(invite: true)
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: firstScreen), "the gate comes before any question about the family")
        app.buttons["gateCancel"].tap()
        // On a GitHub runner the cancelled gate stayed on screen for 7 s, and the Grown-ups tap and the gate's answer both landed on it.
        XCTAssertTrue(app.buttons["gateCancel"].waitForNonExistence(timeout: 20), "cancelling closes the gate")
        XCTAssertFalse(app.alerts["Join this family?"].exists)
        openFamily()
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0", "cancelling the gate joined nothing")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
    }

    /// Until a lawyer's COPPA read, a TestFlight or App Store build has family invites off (`ReleaseBuildUITests` sees that in a
    /// Release build), so an invite link it opens joins nothing: no gate and no question come up. `-uitest-noinvites` turns
    /// invites off in this debug build as a release build has them.
    func testABuildWithInvitesOffDropsAnOpenedInviteBeforeTheGate() {
        launch(invite: true, noInvites: true)
        // The check for no gate starts once the meadow is drawn: a launch screen that lasts past the check would pass it unseen.
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: firstScreen), "the meadow is drawn")
        XCTAssertFalse(app.buttons["gateCancel"].waitForExistence(timeout: 5), "no gate opens for the invite")
        XCTAssertFalse(app.alerts["Join this family?"].exists)
        openFamily()
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "nothing joined")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
    }

    func testSayingNotNowToTheInviteJoinsNothing() {
        launch(invite: true)
        XCTAssertTrue(app.buttons["gateCancel"].waitForExistence(timeout: firstScreen))
        FirstRun.passGate(app)
        XCTAssertTrue(app.alerts["Join this family?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Not now"].tap()
        openFamily()
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
    }

    func testJoiningAFamilyTurnsSyncOnShowsLeaveInsteadOfInviteAndKeepsTheKidsHere() {
        launch(invite: true)
        joinTheFamily()
        openFamily()
        let leave = app.buttons["familyLeave"]
        reveal(leave)
        TapTarget.assertFullFrame(leave, in: app, picture: "family-leave-row")
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "1")
        XCTAssertFalse(app.buttons["familyInvite"].exists, "a joined grown-up leaves, not invites")
        XCTAssertFalse(app.buttons["icloudRemove"].exists, "the owner's copy is not this grown-up's to remove")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["family-open-Maya"].exists, "the kid stays on this device after joining")
    }

    /// MDW-327 review: switching a joined device off and on again rejoins the family instead of starting a zone of its own.
    func testSwitchingAJoinedDeviceOffAndOnKeepsItInTheFamily() {
        launch(invite: true)
        joinTheFamily()
        openFamily()
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        Shown.waitForValue("0", of: toggle, "the tap turned sync off")
        XCTAssertTrue(app.buttons["familyLeave"].exists, "a joined device can leave without turning sync on first")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        Shown.waitForValue("1", of: toggle, "the tap turned sync on again")
        XCTAssertTrue(app.buttons["familyLeave"].waitForExistence(timeout: 3), "still in the family")
        XCTAssertFalse(app.buttons["familyInvite"].exists, "not the owner of a new family")
    }

    /// MDW-327 review: the failure shows where Join was pressed, which is not the owner's invite row.
    func testAFailedJoinSaysSoWhereJoinWasPressedAndJoinsNothing() {
        launch(invite: true, joinFails: true)
        joinTheFamily()
        XCTAssertTrue(app.alerts["Could not join this family"].waitForExistence(timeout: 5))
        TapTarget.save(app, "invite-join-failed")
        app.alerts.buttons["OK"].tap()
        openFamily()
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
    }

    /// MDW-327 review: leaving with sync off must not turn sync on, which would send every kid on the way out.
    func testALeaveWithSyncOffLeavesWithoutTurningSyncOn() {
        launch(invite: true)
        joinTheFamily()
        openFamily()
        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let leave = app.buttons["familyLeave"]
        reveal(leave)
        leave.tap()
        answer("Leave")
        XCTAssertTrue(app.staticTexts["icloudStatus"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["familyLeave"].exists)
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["familyInvite"].waitForExistence(timeout: 3), "after leaving, turning sync on is this grown-up's own family")
    }

    func testLeavingTheFamilyKeepsTheKidsAndTurnsSyncOffAndCancellingStays() {
        launch(invite: true)
        joinTheFamily()
        openFamily()
        let leave = app.buttons["familyLeave"]
        reveal(leave)
        leave.tap()
        XCTAssertTrue(app.alerts["Leave this family?"].waitForExistence(timeout: 3))
        answer("Cancel")
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "1", "cancelling leaves the device in the family")
        leave.tap()
        answer("Leave")
        XCTAssertTrue(app.staticTexts["icloudStatus"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["icloudStatus"].label, "Off. Kids stay on this device only.")
        XCTAssertEqual(app.switches["icloudSwitch"].value as? String, "0")
        XCTAssertFalse(app.buttons["familyLeave"].exists)
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["family-open-Maya"].exists, "the kid stays on this device")
    }
}
