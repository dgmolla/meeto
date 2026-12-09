import XCTest
@testable import MeadowEngine

/// The home map is one trail through the 15 skills with a name on every flower. These run with the real names
/// at the default and the largest text size on an iPhone SE (375 pt), an iPhone 17 Pro (402 pt) and an iPad column.
final class MapLayoutTests: XCTestCase {
    private func names() throws -> [String] { try SkillGraph.loadBundled().skills.map(\.kidName) }
    private let widths: [CGFloat] = [375, 402, 820]
    /// The home screen caps text at xxxLarge, where body text is 23 pt against the default 17.
    private let scales: [CGFloat] = [1, 23.0 / 17.0]

    func testTheTrailHasOneStopPerSkillInSkillOrderClimbingUpward() throws {
        let names = try names()
        XCTAssertEqual(names.count, 15)
        let layout = MapLayout.make(names: names, width: 402, textScale: 1)
        XCTAssertEqual(layout.stops.count, 15)
        for (a, b) in zip(layout.stops, layout.stops.dropFirst()) {
            XCTAssertGreaterThan(a.base.y - b.base.y, 0, "each next skill sits higher")
            XCTAssertGreaterThanOrEqual(a.base.y - b.base.y, 86)
            XCTAssertNotEqual(a.base.x, b.base.x, "the trail switches column at every stop")
        }
    }

    func testColumnsSitAt27And73PercentOfTheWidthAndOfACentredColumnOnIPad() throws {
        let names = try names()
        let phone = MapLayout.make(names: names, width: 400, textScale: 1)
        XCTAssertEqual(Set(phone.stops.map(\.base.x)), [108, 292])
        let pad = MapLayout.make(names: names, width: 1000, textScale: 1)
        XCTAssertEqual(Set(pad.stops.map(\.base.x)), [250 + 135, 250 + 365])
    }

    func testNoStopTouchesAnotherAndEveryNameIsOnScreen() throws {
        let names = try names()
        for width in widths {
            for scale in scales {
                let layout = MapLayout.make(names: names, width: width, textScale: scale)
                let tag = "width \(width) scale \(scale)"
                for s in layout.stops {
                    XCTAssertGreaterThanOrEqual(s.label.minX, 8, "\(names[s.index]) starts on screen, \(tag)")
                    XCTAssertLessThanOrEqual(s.label.maxX, width - 8, "\(names[s.index]) ends on screen, \(tag)")
                    XCTAssertLessThanOrEqual(s.label.width, 126 * 1.3 + 0.01, "a name is at most 126 pt, 130% at the largest size, \(tag)")
                    XCTAssertLessThanOrEqual(s.lines, 3, "\(names[s.index]) needs more than three lines, \(tag)")
                    XCTAssertGreaterThan(s.art.minY, 0)
                    XCTAssertLessThan(s.label.maxY, layout.size.height)
                }
                for a in layout.stops {
                    for b in layout.stops where b.index > a.index {
                        XCTAssertFalse(a.label.intersects(b.label), "names \(names[a.index]) and \(names[b.index]) overlap, \(tag)")
                        XCTAssertFalse(a.label.intersects(b.art), "\(names[a.index])'s name covers \(names[b.index])'s flower, \(tag)")
                        XCTAssertFalse(b.label.intersects(a.art), "\(names[b.index])'s name covers \(names[a.index])'s flower, \(tag)")
                        XCTAssertFalse(a.art.intersects(b.art), "flowers \(names[a.index]) and \(names[b.index]) overlap, \(tag)")
                    }
                }
            }
        }
    }

    func testTheMoreToGrowSignStandsBelowTheTopFadeAndAboveTheLastFlower() throws {
        for width in widths {
            let layout = MapLayout.make(names: try names(), width: width, textScale: 23.0 / 17.0)
            let sign = CGRect(x: layout.signCenter.x - 60, y: layout.signCenter.y - 15, width: 120, height: 30)
            XCTAssertGreaterThanOrEqual(sign.minY, 70, "the sign is fully drawn when scrolled to the top, width \(width)")
            XCTAssertLessThan(sign.maxY, try XCTUnwrap(layout.stops.last).art.minY, "the sign clears the last flower, width \(width)")
            XCTAssertEqual(layout.trail(sceneHeight: layout.size.height, lift: 0).count, 17, "a lead-in, every stop and a lead-out")
        }
    }

    func testTheLongestNameWrapsButNeverPastThreeLinesAtTheLargestSizeOnASmallPhone() throws {
        let names = try names()
        let layout = MapLayout.make(names: names, width: 375, textScale: 23.0 / 17.0)
        let long = try XCTUnwrap(names.firstIndex(of: "Hundreds, tens and ones"))
        XCTAssertGreaterThanOrEqual(layout.stops[long].lines, 2)
        XCTAssertLessThanOrEqual(layout.stops.map(\.lines).max() ?? 0, 3)
    }

    func testLargerTextSpreadsTheStopsAndAnEmptyGraphHasNoStops() throws {
        let names = try names()
        let small = MapLayout.make(names: names, width: 375, textScale: 1)
        let large = MapLayout.make(names: names, width: 375, textScale: 23.0 / 17.0)
        XCTAssertGreaterThan(large.spacing, small.spacing)
        XCTAssertTrue(MapLayout.make(names: [], width: 375, textScale: 1).stops.isEmpty)
    }
}
