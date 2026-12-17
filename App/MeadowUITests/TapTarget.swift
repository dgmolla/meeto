import XCTest

/// Checks a button the way a finger meets it. AGENTS.md: every tap target is at least 44 pt.
enum TapTarget {
    /// Inside a 44 pt target (22 pt each side of its center) and outside a line of 15 to 20 pt text.
    static let edgeOffset: CGFloat = 19

    /// Launch arguments for the smallest system text size. Text shrinks there too, so a short word such as Back
    /// is narrowest and its target width is tested at this size.
    static let smallestTextSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXS"]

    /// Checks the reported frame, then touches the button `edgeOffset` above its center.
    /// `pressed` waits for what the button does and returns true once it happened.
    /// `picture` names a screenshot saved first when MEADOW_SCREENSHOT_DIR is set, for before and after comparisons.
    static func assertFullTarget(_ button: XCUIElement, in app: XCUIApplication, picture: String? = nil,
                                 pressed: () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 5), button.identifier, file: file, line: line)
        bringOnScreen(button, in: app, file: file, line: line)
        assertFullFrame(button, in: app, picture: picture, file: file, line: line)
        let frame = button.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY - edgeOffset)).tap()
        XCTAssertTrue(pressed(), "a touch \(Int(edgeOffset)) pt above the center of \(button.identifier) presses it", file: file, line: line)
    }

    /// Swipes the page holding `button` to its end when the page overflows (the button's bottom edge sits within the page's
    /// 20 pt bottom margin of the scroll view's edge or past it), and asserts the top element moved up. A page that fits
    /// has nothing to scroll and is left alone.
    static func scrollToEnd(of button: String, topBar: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let page = app.scrollViews.containing(.button, identifier: button).firstMatch
        let tile = app.buttons[button]
        guard page.exists, tile.frame.maxY > page.frame.maxY - 19 else { return }
        let top = app.descendants(matching: .any)[topBar]
        let before = top.frame.minY
        page.swipeUp(velocity: .fast)
        XCTAssertLessThan(top.frame.minY, before - 10, "the page scrolled to its end", file: file, line: line)
    }

    /// Drags the page until `element` is wholly inside what the screen shows of it: its scroll view, cut at `cover` where
    /// that floats over the page's end (the grown-up pages' tab bar, the talk-through over a problem). Each drag holds
    /// before letting go, so it stops without a flick, and is as long as the distance that centres the element: one slow
    /// swipe carried a Plan row's top 110 to 130 pt above the screen on an iPhone SE. A page that fits without a scroll
    /// view is the window, cut at `cover`, and is not dragged.
    static func scrollOnScreen(_ element: XCUIElement, coveredBy cover: XCUIElement, in app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        let scroll = app.scrollViews.containing(.any, identifier: element.identifier).firstMatch
        func shown() -> CGRect { shownArea(of: element, coveredBy: cover, in: app) }
        func fits() -> Bool { isShown(element, coveredBy: cover, in: app) }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<6 where scroll.exists && !fits() {
            let area = shown()
            // Positive drags the page up. Capped so both ends of the drag stay inside the area, away from its edges.
            let distance = max(-area.height * 0.6, min(area.height * 0.6, element.frame.midY - area.midY))
            origin.withOffset(CGVector(dx: area.midX, dy: area.midY + distance / 2))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: area.midX, dy: area.midY - distance / 2)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertTrue(fits(), "\(element.identifier) fits inside the page the screen shows: \(element.frame) in \(shown())",
                      file: file, line: line)
    }

    /// What the screen shows of the page holding `element`: its scroll view, or the window when it has none, cut at `cover`
    /// where that floats over the page's end.
    static func shownArea(of element: XCUIElement, coveredBy cover: XCUIElement, in app: XCUIApplication) -> CGRect {
        let scroll = app.scrollViews.containing(.any, identifier: element.identifier).firstMatch
        let window = app.windows.firstMatch.frame
        let area = scroll.exists ? scroll.frame.intersection(window) : window
        guard cover.exists else { return area }
        return CGRect(x: area.minX, y: area.minY, width: area.width, height: min(area.maxY, cover.frame.minY) - area.minY)
    }

    /// Whether `element` is wholly inside what the screen shows of its page, within half a point: frames read on a 3x screen
    /// land on thirds of a point.
    static func isShown(_ element: XCUIElement, coveredBy cover: XCUIElement, in app: XCUIApplication) -> Bool {
        shownArea(of: element, coveredBy: cover, in: app).insetBy(dx: -0.5, dy: -0.5).contains(element.frame)
    }

    /// Waits for the element's label to differ from `old`, the sign that a press moved on to the next question.
    static func labelChanges(_ element: XCUIElement, from old: String, timeout: TimeInterval = 3) -> Bool {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", old), object: element)
        return XCTWaiter().wait(for: [changed], timeout: timeout) == .completed
    }

    /// The reported frame alone, for a button whose press has nothing a UI test can see (Replay only speaks).
    static func assertFullFrame(_ button: XCUIElement, in app: XCUIApplication, picture: String? = nil,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 5), button.identifier, file: file, line: line)
        if let picture { save(app, picture) }
        // Frames read on a 3x screen can come back as 43.999…; a thousandth of a point is not a smaller target.
        XCTAssertGreaterThanOrEqual(button.frame.width, 44 - 0.001, "\(button.identifier) is at least 44 pt wide", file: file, line: line)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44 - 0.001, "\(button.identifier) is at least 44 pt tall", file: file, line: line)
    }

    /// A touch at a coordinate does not scroll the way `tap()` does, so the whole 44 pt band around the center
    /// is brought inside the window first. Swipes, not slow drags: on a sheet over a sheet a slow drag sometimes
    /// moved the sheet instead of its content.
    private static func bringOnScreen(_ button: XCUIElement, in app: XCUIApplication, file: StaticString, line: UInt) {
        let window = app.windows.firstMatch.frame
        func above() -> Bool { button.frame.midY - 22 < window.minY }
        func below() -> Bool { button.frame.midY + 22 > window.maxY }
        let scroll = app.scrollViews.containing(.button, identifier: button.identifier).firstMatch
        for _ in 0..<8 where above() || below() {
            if below() { scroll.swipeUp(velocity: .slow) } else { scroll.swipeDown(velocity: .slow) }
        }
        XCTAssertFalse(above() || below(), "\(button.identifier) is on screen", file: file, line: line)
    }

    /// Saves a picture of the app as `<name>.png` when MEADOW_SCREENSHOT_DIR is set, for before and after comparisons.
    static func save(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}

/// A walkthrough plays on its own, so a test that only needs it over waits for the way out to appear.
enum WalkWait {
    /// The buttons that end a walkthrough: My turn, Next one, and Try again on the hint rung.
    static let doneIds = ["teachDone", "teachNextExample", "tutorReply-0"]

    /// Waits until the walkthrough has played and its way out shows, or until the child's own step asks a question.
    static func forTheEnd(_ app: XCUIApplication, timeout: TimeInterval = 40) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if doneIds.contains(where: { app.buttons[$0].exists }) || app.staticTexts["teachPrompt"].exists { return }
            usleep(100_000)
        }
    }
}
