import XCTest

/// MDW-61 part 2: the flower has six drawn stages and each of the twelve stickers has its own drawing, each still one labelled element.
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
