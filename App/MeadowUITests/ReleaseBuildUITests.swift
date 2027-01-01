import XCTest

/// Until a lawyer's COPPA read, a TestFlight or App Store build shares no kids with another Apple Account: it has no Invite a
/// grown-up row and no words that promise one, as chosen for the pilot builds. Those builds are the Release
/// configuration, which ignores every `-uitest-*` argument, so this walks a fresh install as a grown-up would and turns on the
/// real iCloud switch, which stays on in a simulator: the state where a debug build shows the row. Run it in a Release build on a
/// new simulator (AGENTS.md, Build and test); a debug build keeps the invite, so there it skips.
final class ReleaseBuildUITests: XCTestCase {
    var app: XCUIApplication!

    func testAReleaseBuildWithSyncOnHasNoInviteRowAndNoInviteWords() throws {
        #if DEBUG
        throw XCTSkip("Needs a Release build: xcodebuild test -configuration Release")
        #else
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        if app.buttons["welcomeStart"].waitForExistence(timeout: 5) {
            // The first kid is saved once the hand-off shows, and the next launch opens the meadow instead of the check.
            FirstRun.addFirstKid(app, name: "Maya")
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(app.buttons["homeGrownUps"].waitForExistence(timeout: 5))
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.tabBars.buttons["Family"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Family"].tap()

        let toggle = app.switches["icloudSwitch"]
        reveal(toggle)
        if toggle.value as? String == "0" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        Shown.waitForValue("1", of: toggle, "sync is on")
        let remove = app.buttons["icloudRemove"]
        reveal(remove)
        TapTarget.save(app, "release-icloud-section")
        XCTAssertFalse(app.buttons["familyInvite"].exists, "no Invite a grown-up row beside the owner's other sync-on rows")
        XCTAssertEqual(app.staticTexts["icloudFooter"].label,
                       "Keeps your kids' nicknames, age guesses, progress and the plan, with any reward you write, in your own iCloud so your family's devices on this Apple Account match. Meadow has no server and cannot read them.")

        let privacy = app.descendants(matching: .any)["privacyNote"]
        reveal(privacy)
        TapTarget.save(app, "release-privacy-note")
        XCTAssertTrue(privacy.label.hasSuffix("No Meadow account. Your kids' records are kept in your own iCloud, which Meadow cannot read. Only what a grown-up chooses to share goes anywhere else."),
                      privacy.label)

        reveal(remove)
        remove.tap()
        XCTAssertTrue(app.alerts["Remove Meadow's copy from iCloud?"].waitForExistence(timeout: 3))
        TapTarget.save(app, "release-remove-copy")
        XCTAssertTrue(alertSays("Sync turns off. Your kids stay on this device, and other devices keep what they have but stop matching."))
        app.alerts.buttons["Cancel"].tap()

        let removeKid = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "family-remove-")).firstMatch
        reveal(removeKid)
        removeKid.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 3))
        TapTarget.save(app, "release-remove-kid")
        XCTAssertTrue(alertSays("Their progress and streak will be deleted on this device, your other devices and your iCloud. This cannot be undone."))
        app.alerts.buttons["Cancel"].tap()
        #endif
    }

    /// Drags the Family page until the element is wholly above the tab bar.
    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier)
        TapTarget.scrollOnScreen(element, coveredBy: app.tabBars.firstMatch, in: app)
    }

    /// An alert's message, matched by predicate: the words can be longer than the 128 characters an identifier query allows.
    private func alertSays(_ words: String) -> Bool {
        app.alerts.staticTexts.matching(NSPredicate(format: "label == %@", words)).firstMatch.waitForExistence(timeout: 3)
    }
}
