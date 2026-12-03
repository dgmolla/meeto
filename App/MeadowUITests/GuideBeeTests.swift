import XCTest

/// The guide bee keeps its VoiceOver label and stays one accessibility element at every size it is drawn at (STEERING PR 9).
final class GuideBeeTests: XCTestCase {
    func testTheBeeIsOneLabelledElementAtEverySize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-bees"]
        app.launch()
        let bees = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your guide, a bee'"))
        XCTAssertTrue(bees.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(bees.count, 3, "one labelled element for each of the three sizes")
        for i in 0..<bees.count {
            XCTAssertEqual(bees.element(boundBy: i).children(matching: .any).count, 0, "the bee exposes no parts of its drawing")
        }
    }
}
