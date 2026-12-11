import XCTest

/// At the largest text size, words scrolled up to a grown-up page's Done bar fade into the page before they reach it.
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

        // The scroll view runs on under the tab bar, and on iOS 17 a drag that starts on that opaque bar never scrolls the
        // page, so every drag starts above the bar.
        let tabBar = app.tabBars.firstMatch
        let bottom = tabBar.exists ? min(scroll.frame.maxY, tabBar.frame.minY) : scroll.frame.maxY
        // Slow drags that hold before letting go stop without a flick, so the note's middle lands on the bar's edge.
        func drag(by distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: scroll.frame.midX, dy: bottom - 20))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        let reach = bottom - scroll.frame.minY - 40
        for _ in 0..<15 where note.frame.midY - scroll.frame.minY > reach { drag(by: reach) }
        drag(by: note.frame.midY - scroll.frame.minY)

        // The band is the top of what the page shows, under the bar. 14 pt is more than the gap between two lines of the
        // note at this size, so a line cut at the edge always puts its letters in the band.
        let edge = scroll.frame.minY, band: CGFloat = 14
        XCTAssertLessThan(note.frame.minY, edge, "the note reaches up under the bar")
        XCTAssertGreaterThan(note.frame.maxY, edge + band + 40, "the note still shows below the band")

        let shot = app.screenshot()
        XCTContext.runActivity(named: "Kids footer at the Done bar's edge") { activity in
            let attachment = XCTAttachment(screenshot: shot)
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/family-bar-edge.png"))
        }
        guard let pixels = ScreenPixels(shot, pointsWide: app.frame.width) else { return XCTFail("the screenshot has no pixels") }
        let below = CGRect(x: note.frame.minX, y: edge + band + 4, width: note.frame.width, height: note.frame.maxY - edge - band - 8)
        let page = pixels.lightest(in: below), ink = pixels.darkest(in: below)
        XCTAssertLessThan(Int(ink) + 60, Int(page), "the note's lines below the band are drawn in ink on the page")
        // Every pixel in the band is nearer the page than the note's own ink: what reaches the bar has faded.
        let darkestAtEdge = pixels.darkest(in: CGRect(x: note.frame.minX, y: edge + 1, width: note.frame.width, height: band))
        XCTAssertGreaterThan(Int(darkestAtEdge), (Int(ink) + Int(page)) / 2,
                             "the note fades before the Done bar instead of being cut there (ink \(ink), page \(page), at the edge \(darkestAtEdge))")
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
