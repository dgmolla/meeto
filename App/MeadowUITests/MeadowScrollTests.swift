import XCTest

/// Scrolling the meadow with most flowers grown, where every grown flower sways. It records scroll and deceleration timings
/// so a before and after run can be compared; it asserts only that the meadow scrolls, since the numbers depend on the machine.
final class MeadowScrollTests: XCTestCase {
    func testScrollingAGrownMeadowRecordsHitches() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-uitest-silent", "-uitest-seed", "5", "-uitest-grown", "-uitest-scroll", "top"]
        app.launch()
        let meadow = app.scrollViews.firstMatch
        XCTAssertTrue(meadow.waitForExistence(timeout: 5))
        let options = XCTMeasureOptions(); options.iterationCount = 5
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            meadow.swipeUp(velocity: .fast)
            meadow.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(app.buttons["homeStart"].exists || app.buttons["homePlacement"].exists, "the meadow is still showing")
    }
}
