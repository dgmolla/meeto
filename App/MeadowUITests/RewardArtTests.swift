import XCTest

/// The gallery draws the flower's six stages and the twelve stickers, and each stays one labelled element for VoiceOver. How they look is judged from the gallery picture, not here.
final class RewardArtTests: XCTestCase {
    func testEveryFlowerStageAndStickerIsOneLabelledPicture() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-art"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any.matching(NSPredicate(format: "label == 'A seed'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(any.matching(NSPredicate(format: "label == 'A flower growing'")).count, 4)
        XCTAssertEqual(any.matching(NSPredicate(format: "label == 'A flower in bloom'")).count, 1)
        let stickers = any.matching(NSPredicate(format: "label BEGINSWITH 'Sticker: '"))
        XCTAssertEqual(stickers.count, 12)
        if let dir = ProcessInfo.processInfo.environment["MEADOW_SCREENSHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/art.png"))
        }
    }
}
