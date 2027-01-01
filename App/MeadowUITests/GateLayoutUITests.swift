import XCTest

/// The grown-ups gate at the largest text size it allows.
/// Guards a bug fix: on an iPhone SE the title read "Grown-u…" and the question "8 × 9…", though AGENTS.md says
/// layouts survive the largest allowed size. The words are read from the screen's pixels, because an element's
/// label keeps its whole text even when the screen cuts it.
final class GateLayoutUITests: XCTestCase {
    var app: XCUIApplication!

    /// The largest system text size; the gate caps it at its own largest allowed size.
    static let largestTextSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    func launch(noProfiles: Bool, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"]
            + (noProfiles ? ["-uitest-noprofiles"] : []) + Self.largestTextSize + extra
        app.launch()
    }

    func testAtTheLargestTextSizeTheGrownUpsGateReadsWhole() {
        launch(noProfiles: false)
        app.buttons["homeGrownUps"].tap()
        assertGateReadsWhole(title: "Grown-ups only", picture: "gate-largest")
    }

    func testAtTheLargestTextSizeTheFirstRunGateReadsWhole() {
        launch(noProfiles: true)
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        assertGateReadsWhole(title: "A grown-up sets up", picture: "first-run-gate-largest")
    }

    /// A wrong answer adds a line, and a third adds the pause line; neither may cut the gate or push it out of reach.
    func testAtTheLargestTextSizeTheGateStaysWholeAfterWrongAnswers() {
        // Reading the paused gate took longer than its 15 s pause on GitHub's runners, and the gate went back to a question mid-read.
        launch(noProfiles: false, extra: ["-uitest-gatepause", "600"])
        app.buttons["homeGrownUps"].tap()
        pressAWrongChoice()
        let tryAgain = "Not quite. Here is a new one."
        XCTAssertTrue(app.staticTexts[tryAgain].waitForExistence(timeout: 3))
        assertGateReadsWhole(title: "Grown-ups only", note: (app.staticTexts[tryAgain], tryAgain), picture: "gate-wrong-largest")
        pressAWrongChoice()
        pressAWrongChoice()
        XCTAssertTrue(app.staticTexts["gateLocked"].waitForExistence(timeout: 3))
        assertGateReadsWhole(title: "Grown-ups only", note: (app.staticTexts["gateLocked"], "Too many tries. Please wait a moment."),
                             picture: "gate-paused-largest")
    }

    /// Every line of the gate reads whole on screen, the question on one line, and every choice and Cancel can be reached.
    func assertGateReadsWhole(title: String, note: (XCUIElement, String)? = nil, picture: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let titleText = app.staticTexts["gateTitle"], question = app.staticTexts["gateQuestion"]
        XCTAssertTrue(titleText.waitForExistence(timeout: 5), file: file, line: line)
        bringIntoView(titleText)
        TapTarget.save(app, picture)
        XCTAssertEqual(read(titleText), title, "the whole title shows", file: file, line: line)
        let hint = "Ask a grown-up to answer."
        XCTAssertEqual(read(app.staticTexts[hint]), hint, file: file, line: line)
        if let (element, words) = note {
            bringIntoView(element)
            XCTAssertEqual(read(element), words, file: file, line: line)
        }

        bringIntoView(question)
        let factors = question.label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        XCTAssertEqual(factors.count, 2, "the question asks for one product: \(question.label)", file: file, line: line)
        let shown = ScreenText.lines(in: question, of: app)
        XCTAssertEqual(shown.count, 1, "the question stays on one line: \(shown)", file: file, line: line)
        // Text recognition reads × as x or X, drops spaces, and once read the drawn = as ÷, so the sign between the
        // factors and the ? is any one character. A cut question ends in an ellipsis before the ?, so the ? proves the
        // tail is drawn.
        let squeezed = shown.joined().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "×", with: "x").lowercased()
        let factorsShown = "\(factors.first ?? 0)x\(factors.last ?? 0)"
        XCTAssertTrue(squeezed.hasPrefix(factorsShown) && squeezed.hasSuffix("?") && squeezed.count == factorsShown.count + 2,
                      "the whole question shows, = and ? included: \(shown)", file: file, line: line)

        // A choice is two digits in a tile half the gate wide, so reaching it is the risk; text recognition misread
        // a whole "60" tile as "09", so the choices are checked by place, not by reading.
        for target in (0..<4).map({ app.buttons["gateChoice-\($0)"] }) { bringIntoView(target, file: file, line: line) }
        // Cancel sits in a bar above the gate's scroll view, so it never scrolls away.
        XCTAssertTrue(app.windows.firstMatch.frame.contains(app.buttons["gateCancel"].frame), "Cancel is on screen", file: file, line: line)
        TapTarget.assertFullFrame(app.buttons["gateCancel"], in: app, file: file, line: line)
        TapTarget.save(app, picture + "-end")
    }

    /// The lines drawn inside `element`, joined as one sentence; a line that ends in a hyphen joins the next with no space.
    func read(_ element: XCUIElement) -> String {
        bringIntoView(element)
        let lines = ScreenText.lines(in: element, of: app)
            .map { $0.replacingOccurrences(of: "[‐‑–]", with: "-", options: .regularExpression) }
        return lines.reduce("") { text, line in
            text.isEmpty ? line : text.hasSuffix("-") ? text + line : text + " " + line
        }
    }

    /// Scrolls the gate until all of `element` is inside what the screen shows of it, when the gate is taller than the
    /// screen. That is the gate's scroll view, not the window: the scroll view starts a margin below the status bar and
    /// cuts off what it scrolls there, so a title inside the window can still be cut at its top.
    func bringIntoView(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        let scroll = app.scrollViews.containing(.staticText, identifier: "gateTitle").firstMatch
        func shown() -> CGRect { scroll.exists ? window.intersection(scroll.frame) : window }
        func inside() -> Bool { shown().contains(element.frame) }
        for _ in 0..<8 where !inside() {
            if element.frame.maxY > shown().maxY { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        }
        XCTAssertTrue(inside(), "\(element.identifier.isEmpty ? element.label : element.identifier) can be brought on screen",
                      file: file, line: line)
    }

    func pressAWrongChoice() {
        let question = app.staticTexts["gateQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        let factors = question.label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        let product = (factors.first ?? 0) * (factors.last ?? 0)
        guard let wrong = (0..<4).map({ app.buttons["gateChoice-\($0)"] }).first(where: { $0.label != "\(product)" }) else {
            return XCTFail("the gate offers a wrong choice")
        }
        wrong.tap()
    }
}
