import XCTest

/// Home is the meadow: today's flower in view, kid faces and a greeting on top, one paper day card with the big button at the bottom.
final class HomeUITests: XCTestCase {
    var app: XCUIApplication!

    func launch(_ extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + extra
        app.launch()
    }

    func testHomeShowsTheMeadowTheStreakAndNextLessonWithoutScrolling() {
        launch(["-uitest-report"])
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["homeStart"].label, "Let's go")
        XCTAssertTrue(app.buttons["homeStart"].isHittable, "the big button is on screen, not below the fold")
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertTrue(streak.waitForExistence(timeout: 3))
        XCTAssertEqual(streak.label, "5 days in a row")
        XCTAssertTrue(streak.isHittable, "the streak is visible without scrolling")
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "current", "the meadow is the home")
        XCTAssertTrue(app.buttons["homeGrownUps"].isHittable)
    }

    func testAZeroStreakReadsGentlyAndNeverShowsLoss() {
        launch()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertEqual(streak.label, "Start your streak")
        for word in ["lost", "broke", "missed", "0 days"] { XCTAssertFalse(streak.label.lowercased().contains(word)) }
    }

    func testNextLessonStartsTheDaysLesson() {
        launch()
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.staticTexts["openTitle"].waitForExistence(timeout: 5))
    }

    func testFinishingALessonLandsBackOnTheMeadowWithTheStreakGrown() {
        launch()
        app.buttons["homeStart"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.buttons["startButton"].tap()
        var guardCount = 0
        while !app.staticTexts["doneTitle"].exists && guardCount < 40 {
            guardCount += 1
            if app.buttons["walkPause"].exists && !app.buttons["teachDone"].exists && !app.buttons["teachNextExample"].exists { WalkWait.forTheEnd(app); continue }
            if app.buttons["teachDone"].exists { app.buttons["teachDone"].tap(); continue }
            if app.staticTexts["equation"].waitForExistence(timeout: 2) {
                let answer = ProblemReader.answer(app) ?? 0
                if app.buttons["checkTapped"].exists {
                    for slot in 0..<answer { app.otherElements["slot-\(slot)"].firstMatch.tap() }
                    app.buttons["checkTapped"].tap()
                } else { app.buttons["\(answer)"].tap() }
            }
        }
        XCTAssertTrue(app.staticTexts["doneTitle"].waitForExistence(timeout: 5))
        app.buttons["meadowButton"].tap()
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5), "the close lands on the home meadow, no second meadow screen")
        let streak = app.otherElements["streakLabel"].exists ? app.otherElements["streakLabel"] : app.staticTexts["streakLabel"]
        XCTAssertEqual(streak.label, "1 day in a row")
        XCTAssertEqual(app.buttons["flower-parts5"].firstMatch.value as? String, "passedAlone")
    }

    func testANewKidSeesTheMeadowWithLetsSeeWhereYouAreInTheSameSlot() {
        launch(["-uitest-noprofiles"])
        FirstRun.addFirstKid(app, name: "Leo")
        app.terminate()
        app.launchArguments = ["-uitest-silent", "-uitest-seed", "5"]
        app.launch()
        XCTAssertTrue(app.buttons["homePlacement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["homePlacement"].isHittable)
        XCTAssertFalse(app.buttons["homeStart"].exists, "no lesson and no invented progress before placement")
        XCTAssertTrue(app.buttons["flower-count20"].firstMatch.exists, "the meadow is behind it")
    }

    /// Guards a bug fix: a touch on the Grown-ups capsule above its word did nothing (AGENTS.md: every tap target is at least 44 pt).
    func testGrownUpsTakesATouchAnywhereOnItsCapsule() {
        launch()
        TapTarget.assertFullTarget(app.buttons["homeGrownUps"], in: app, picture: "home") {
            app.staticTexts["gateTitle"].waitForExistence(timeout: 3)
        }
    }

    /// Guards a bug fix: on the calm screen shown when the lessons cannot load, Grown-ups reported a target 19.5 pt tall.
    func testWhenLessonsCannotLoadGrownUpsIsAFullSizeTarget() {
        launch(["-uitest-nolessons"])
        TapTarget.assertFullTarget(app.buttons["homeGrownUps"], in: app, picture: "lessons-unavailable") {
            app.staticTexts["gateTitle"].waitForExistence(timeout: 3)
        }
    }

    /// Approved redesign: the day card names today's flower and its caption, and the other flowers stay reachable.
    func testDayCardNamesTodaysFlowerAndOtherFlowersKeepTheirLabels() {
        launch(["-uitest-report"])
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["dayCardFlower"].label, "Parts of 5", "the day card names today's flower")
        XCTAssertTrue(app.staticTexts["Today's flower"].exists)
        XCTAssertEqual(app.buttons["flower-count20"].firstMatch.label, "Counting", "a flower that is not today's keeps its spoken name")
    }

    /// Every flower, grown or not, wears its name on a marker in full ink; the map once named only today's flower.
    /// A finished, today's and a later flower each draw their own name, read from the pixels the way a kid would read it.
    func testEveryFlowerWearsItsNameWhateverItHasGrownTo() {
        launch(["-uitest-passed", "5"])   // the sixth skill, sub10, is today's flower
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 5))
        let cardTop = app.otherElements["dayCardTop"].frame.minY
        // The later flower is a seed or an unchecked skill; either way it has not grown, so its state is not pinned.
        for (id, name, state) in [("add10", "Adding to 10", "passedAlone"), ("sub10", "Taking away", "current"), ("add20", "Adding to 20", nil)] {
            let flower = app.buttons["flower-\(id)"].firstMatch
            XCTAssertTrue(flower.waitForExistence(timeout: 5), id)
            // `hittable` asked of a flower still off screen, before the meadow had scrolled to today's flower on a GitHub runner, failed
            // the test instead of reading false, so it is asked only once the flower's frame is inside the window.
            let window = app.windows.firstMatch.frame
            let inView = NSPredicate { _, _ in window.contains(flower.frame) && flower.isHittable }
            XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: inView, object: nil)], timeout: 10), .completed,
                           "\(id) is in view: \(flower.frame) in \(window)")
            if let state { XCTAssertEqual(flower.value as? String, state, id) }
            XCTAssertLessThan(flower.frame.maxY, cardTop, "\(name)'s marker ends above the day card")
            let drawn = ScreenText.lines(in: flower, of: app).joined(separator: " ")
            XCTAssertTrue(drawn.hasSuffix(name), "\(name) is drawn on its marker; read: \(drawn)")
        }
    }

    /// Guards a bug fix: on an iPhone SE at the largest text size, today's flower name was cut to "tens and o…".
    /// The marker is the narrowest on a small screen; the whole name must show and stay above the day card.
    /// It catches the cut only at SE width: on a wider phone such as the iPhone 17 Pro, the name has room at a smaller scale.
    func testTodaysLongestFlowerNameShowsWholeAboveTheDayCardAtTheLargestTextSize() {
        launch(["-uitest-passed", "13"] + GateLayoutUITests.largestTextSize)   // the 14th skill, place2, becomes today's flower
        let flower = app.buttons["flower-place2"].firstMatch
        XCTAssertTrue(flower.waitForExistence(timeout: 5))
        XCTAssertEqual(flower.label, "Hundreds, tens and ones")
        XCTAssertTrue(app.buttons["homeStart"].waitForExistence(timeout: 3))
        // On a small screen today's flower starts below the fold; the meadow scrolls it into view a moment after it appears.
        let inView = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: flower)
        XCTAssertEqual(XCTWaiter().wait(for: [inView], timeout: 3), .completed, "today's flower is in view")
        // The pill is the flower's lowest part, so its lines are the last ones read; the bee beside the bud may read as stray marks above them.
        let drawn = ScreenText.lines(in: flower, of: app).joined(separator: " ")
        XCTAssertTrue(drawn.hasSuffix("Hundreds, tens and ones"), "the whole name is drawn, nothing cut; read: \(drawn)")
        let cardTop = app.otherElements["dayCardTop"].frame.minY
        XCTAssertLessThan(flower.frame.maxY, cardTop, "the name marker ends above the day card")
    }

    /// The shared parts later screens use. AGENTS.md: a 44 pt target needs its frame inside the label, so the touch is
    /// made off-center; at the smallest text size the word is narrowest.
    func testBeeHelpIsAFullTargetAndBudsReadAsProgress() {
        launch(["-uitest-parts"] + TapTarget.smallestTextSize)
        let help = app.buttons["helpButton"]
        TapTarget.assertFullTarget(help, in: app) { app.staticTexts["helped"].waitForExistence(timeout: 2) }
        XCTAssertEqual(help.label, "Help from the bee")
        let buds = app.otherElements["partsBuds"].exists ? app.otherElements["partsBuds"] : app.staticTexts["partsBuds"]
        XCTAssertEqual(buds.label, "On the way to done")
        XCTAssertEqual(buds.value as? String, "3 of 9", "the count is read once, as the value")
    }
}
