import XCTest

/// At the largest text size, words scrolled up to a bar (Done, Back or Cancel) over a scroll view fade into the page before they reach it.
/// Guards a bug fix: on the Family tab a line of a note showed sliced in half right under Done, because the page's scroll
/// view cut its text at a plain edge there. The pixels are read from the screen, since the accessibility tree reports the
/// note whole however the screen cuts it.
final class BarEdgeUITests: XCTestCase {
    var app: XCUIApplication!

    func testAtTheLargestTextSizeScrolledTextFadesBeforeTheDoneBar() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-kids"] + GateLayoutUITests.largestTextSize
        app.launch()
        app.buttons["homeGrownUps"].tap()
        FirstRun.passGate(app)
        app.tabBars.buttons["Family"].tap()
        XCTAssertTrue(app.staticTexts["manageTitle"].waitForExistence(timeout: 5))
        let scroll = app.scrollViews.containing(.staticText, identifier: "manageTitle").firstMatch
        // The Kids footer: several lines at this size, with more of the page below it, so it can be scrolled to the edge.
        let note = app.staticTexts["kidsFooter"]
        XCTAssertTrue(note.exists, "the Kids footer is on the Family tab")

        fadesAtTheBarEdge(scroll: scroll, note: note, picture: "family-bar-edge")
    }

    /// The first-run Add a kid form, whose Back bar sits over its scroll view.
    func testAtTheLargestTextSizeTheFirstRunFormFadesBeforeTheBackBar() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-noprofiles"] + GateLayoutUITests.largestTextSize
        app.launch()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.staticTexts["formTitle"].waitForExistence(timeout: 5))
        let scroll = app.scrollViews.containing(.staticText, identifier: "formTitle").firstMatch
        fadesAtTheBarEdge(scroll: scroll, note: app.staticTexts["formTitle"], picture: "first-run-form-bar-edge",
                       above: app.buttons["formSave"], aim: 0.75, showsBelow: 15)
    }

    /// The form's page ends over the Save button, which does not scroll. At rest, text that runs on below the page's bottom edge
    /// fades into the page there instead of being cut at a hard edge. Skips where the whole page fits.
    func testAtTheLargestTextSizeTheFirstRunFormFadesBeforeTheSaveBar() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-noprofiles"] + GateLayoutUITests.largestTextSize
        app.launch()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        XCTAssertTrue(app.staticTexts["formTitle"].waitForExistence(timeout: 5))
        let scroll = app.scrollViews.containing(.staticText, identifier: "formTitle").firstMatch
        // The page ends at the top of the Save bar, which has 10 pt of padding above the button (Onboarding's safeAreaInset);
        // the scroll view's own frame runs on under the bar.
        let edge = app.buttons["formSave"].frame.minY - 10, band: CGFloat = 14
        // Moves the page by slow held drags that start above Save (a drag that starts on it never scrolls) until the last
        // note, which runs to several lines at this size, starts a band or two above the edge, so the edge cuts its first line.
        // The page ignores about the first 10 pt of a drag (touch slop), so each drag is 10 pt longer than the move it wants.
        let note = scroll.staticTexts["Only a nickname and an age are kept, on this device."]
        XCTAssertTrue(note.exists)
        try XCTSkipIf(note.frame.maxY <= edge, "the whole form fits above Save on this screen, so nothing runs on below its edge")
        for _ in 0..<6 where !(edge - 3 * band <= note.frame.minY && note.frame.minY <= edge - band) {
            let move = note.frame.minY - (edge - 2 * band)
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: scroll.frame.midX, dy: edge - 20))
            let distance = move + (move > 0 ? 10 : -10)
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertLessThanOrEqual(note.frame.minY, edge - band, "the note starts a band or more above the page's bottom edge")
        XCTAssertGreaterThan(note.frame.maxY, edge + 8, "the edge cuts the note")
        let shot = app.screenshot()
        XCTContext.runActivity(named: "first-run-form-save-edge") { activity in
            let attachment = XCTAttachment(screenshot: shot)
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/first-run-form-save-edge.png"))
        }
        guard let pixels = ScreenPixels(shot, pointsWide: app.frame.width) else { return XCTFail("the screenshot has no pixels") }
        let above = CGRect(x: note.frame.minX, y: edge - 110, width: note.frame.width, height: 110 - band - 8)
        let page = pixels.lightest(in: above), ink = pixels.darkest(in: above)
        XCTAssertLessThan(Int(ink) + 60, Int(page), "the text above the band is drawn in ink on the page")
        let darkestAtEdge = pixels.darkest(in: CGRect(x: note.frame.minX, y: edge - band, width: note.frame.width, height: band - 1))
        XCTAssertGreaterThan(Int(darkestAtEdge), (Int(ink) + Int(page)) / 2,
                             "the text fades before the Save bar instead of being cut there (ink \(ink), page \(page), at the edge \(darkestAtEdge))")
    }

    /// With the keyboard up the page above it is short and the field sits at its bottom edge: the typed nickname must not be faded there.
    func testAtTheLargestTextSizeTheFirstRunFormFieldStaysCrispWhileTyping() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-noprofiles"] + GateLayoutUITests.largestTextSize
        app.launch()
        XCTAssertTrue(app.buttons["welcomeStart"].waitForExistence(timeout: 5))
        app.buttons["welcomeStart"].tap()
        FirstRun.passGate(app)
        let field = app.textFields["nicknameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Leo")
        let shot = app.screenshot()
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/first-run-form-typing.png"))
        }
        guard let pixels = ScreenPixels(shot, pointsWide: app.frame.width) else { return XCTFail("the screenshot has no pixels") }
        // The foot of the letters is where a bottom fade shows first: the top of "Leo" stays dark either way.
        let lower = CGRect(x: field.frame.minX + 16, y: field.frame.minY + field.frame.height * 0.6, width: field.frame.width - 32, height: field.frame.height * 0.25)
        let typed = pixels.darkest(in: lower)
        XCTAssertLessThan(Int(typed), 90, "the foot of the typed nickname is drawn in full ink (darkest \(typed))")
    }

    /// The gate scrolls only where it does not fit, so this runs on a small phone and skips on one that shows it whole.
    func testAtTheLargestTextSizeTheGateFadesBeforeTheCancelBarWhereItScrolls() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5"] + GateLayoutUITests.largestTextSize
        app.launch()
        app.buttons["homeGrownUps"].tap()
        XCTAssertTrue(app.staticTexts["gateTitle"].waitForExistence(timeout: 5))
        let scroll = app.scrollViews.containing(.staticText, identifier: "gateTitle").firstMatch
        try XCTSkipUnless(scroll.exists, "the gate fits this screen whole, so it does not scroll")
        fadesAtTheBarEdge(scroll: scroll, note: app.staticTexts["gateTitle"], picture: "gate-bar-edge")
    }

    /// Scrolls the aimed point of `note` up to the scroll view's top edge, under the bar, or as near as the page scrolls, and expects what reaches the edge to have faded.
    ///
    /// `aim` is how far down the note, from 0 at its top to 1 at its bottom, the edge falls: a note of several lines has gaps
    /// between them, so a title is aimed at its last line's middle. `showsBelow` is how much of the note must still show under
    /// the band. `above` is a control that rides over the bottom of the page (the form's Save): a drag that starts on it never scrolls.
    private func fadesAtTheBarEdge(scroll: XCUIElement, note: XCUIElement, picture: String, above: XCUIElement? = nil,
                                   aim: CGFloat = 0.5, showsBelow: CGFloat = 40) {
        // The scroll view runs on under the tab bar, and on iOS 17 a drag that starts on that opaque bar never scrolls the
        // page, so every drag starts above the bar.
        let tabBar = app.tabBars.firstMatch
        var bottom = tabBar.exists ? min(scroll.frame.maxY, tabBar.frame.minY) : scroll.frame.maxY
        if let above, above.exists { bottom = min(bottom, above.frame.minY) }
        // Slow drags that hold before letting go stop without a flick, so the aimed point lands on the bar's edge, or as near as the page scrolls.
        func drag(by distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: scroll.frame.midX, dy: bottom - 20))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        let reach = bottom - scroll.frame.minY - 40
        func aimed() -> CGFloat { note.frame.minY + note.frame.height * aim - scroll.frame.minY }
        for _ in 0..<15 where aimed() > reach { drag(by: reach) }
        drag(by: aimed())

        // The band is the top of what the page shows, under the bar. A line cut at the edge puts its letters in the band, so
        // the aimed point must fall inside a line, or the line's top must reach the band, as `aim` is chosen to make it.
        let edge = scroll.frame.minY, band: CGFloat = 14
        XCTAssertLessThan(note.frame.minY, edge, "the note reaches up under the bar")
        XCTAssertGreaterThan(note.frame.maxY, edge + band + showsBelow, "the note still shows below the band")

        let shot = app.screenshot()
        XCTContext.runActivity(named: "\(picture) at the bar's edge") { activity in
            let attachment = XCTAttachment(screenshot: shot)
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(picture).png"))
        }
        guard let pixels = ScreenPixels(shot, pointsWide: app.frame.width) else { return XCTFail("the screenshot has no pixels") }
        let below = CGRect(x: note.frame.minX, y: edge + band + 4, width: note.frame.width, height: note.frame.maxY - edge - band - 8)
        let page = pixels.lightest(in: below), ink = pixels.darkest(in: below)
        XCTAssertLessThan(Int(ink) + 60, Int(page), "the note's lines below the band are drawn in ink on the page")
        // Every pixel in the band is nearer the page than the note's own ink: what reaches the bar has faded.
        let darkestAtEdge = pixels.darkest(in: CGRect(x: note.frame.minX, y: edge + 1, width: note.frame.width, height: band))
        XCTAssertGreaterThan(Int(darkestAtEdge), (Int(ink) + Int(page)) / 2,
                             "the note fades before the bar instead of being cut there (ink \(ink), page \(page), at the edge \(darkestAtEdge))")
    }
}

/// A screenshot's pixels, read through an 8-bit RGBA copy. A pixel's darkness is its lowest channel, so muted, ink,
/// green and red text all read as dark against the cream page and the paper rows.
struct ScreenPixels {
    let width: Int, height: Int, scale: CGFloat
    private let bytes: [UInt8]

    init?(_ shot: XCUIScreenshot, pointsWide: CGFloat) {
        guard let image = shot.image.cgImage else { return nil }
        let w = image.width, h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        width = w; height = h; scale = CGFloat(w) / pointsWide; bytes = data
    }

    /// The lowest channel of the darkest pixel inside `rect`, in points.
    func darkest(in rect: CGRect) -> UInt8 { values(in: rect).min() ?? 255 }
    /// The lowest channel of the lightest pixel inside `rect`, in points.
    func lightest(in rect: CGRect) -> UInt8 { values(in: rect).max() ?? 0 }

    private func values(in rect: CGRect) -> [UInt8] {
        let x0 = max(0, Int((rect.minX * scale).rounded(.up))), x1 = min(width, Int((rect.maxX * scale).rounded(.down)))
        let y0 = max(0, Int((rect.minY * scale).rounded(.up))), y1 = min(height, Int((rect.maxY * scale).rounded(.down)))
        guard x0 < x1, y0 < y1 else { return [] }
        var out: [UInt8] = []
        out.reserveCapacity((x1 - x0) * (y1 - y0))
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * width + x) * 4
                out.append(min(bytes[i], bytes[i + 1], bytes[i + 2]))
            }
        }
        return out
    }
}
