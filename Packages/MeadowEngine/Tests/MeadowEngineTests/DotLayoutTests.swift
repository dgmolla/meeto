import XCTest
@testable import MeadowEngine

/// Dot pictures are drawn in rows of five and frames of ten, never six or seven across.
final class DotLayoutTests: XCTestCase {
    func testCellsRunInRowsOfFiveAndFramesOfTen() {
        XCTAssertEqual(DotLayout.cell(forSlot: 0), .init(frame: 0, row: 0, column: 0))
        XCTAssertEqual(DotLayout.cell(forSlot: 4), .init(frame: 0, row: 0, column: 4))
        XCTAssertEqual(DotLayout.cell(forSlot: 5), .init(frame: 0, row: 1, column: 0))
        XCTAssertEqual(DotLayout.cell(forSlot: 9), .init(frame: 0, row: 1, column: 4))
        XCTAssertEqual(DotLayout.cell(forSlot: 10), .init(frame: 1, row: 0, column: 0))
        XCTAssertEqual(DotLayout.cell(forSlot: 19), .init(frame: 1, row: 1, column: 4))
    }

    func testFrameCountsAndRowLengths() {
        XCTAssertEqual(DotLayout.frameCount(forTotal: 0), 0)
        XCTAssertEqual(DotLayout.frameCount(forTotal: 10), 1)
        XCTAssertEqual(DotLayout.frameCount(forTotal: 11), 2)
        XCTAssertEqual(DotLayout.frameCount(forTotal: 20), 2)
        XCTAssertEqual(DotLayout.rowLengths(forTotal: 20), [[5, 5], [5, 5]])
        XCTAssertEqual(DotLayout.rowLengths(forTotal: 11), [[5, 5], [1]])
        XCTAssertEqual(DotLayout.rowLengths(forTotal: 7), [[5, 2]])
        XCTAssertEqual(DotLayout.rowLengths(forTotal: 5), [[5]])
        XCTAssertEqual(DotLayout.rowLengths(forTotal: 3), [[3]])
    }

    func testNoRowIsEverLongerThanFiveAndEveryFullRowIsFive() {
        for total in 1...20 {
            let frames = DotLayout.rowLengths(forTotal: total)
            XCTAssertEqual(frames.flatMap { $0 }.reduce(0, +), total, "every dot has a place: \(total)")
            for (i, rows) in frames.enumerated() {
                XCTAssertLessThanOrEqual(rows.reduce(0, +), 10)
                for (j, len) in rows.enumerated() {
                    XCTAssertTrue((1...5).contains(len), "\(total): row \(len)")
                    let last = i == frames.count - 1 && j == rows.count - 1
                    if !last { XCTAssertEqual(len, 5, "\(total): a row before the last is a full five") }
                }
            }
        }
    }

    func testEverySlotMapsToADistinctCellInsideItsFrame() {
        var seen = Set<[Int]>()
        for slot in 0..<20 {
            let c = DotLayout.cell(forSlot: slot)
            XCTAssertTrue(seen.insert([c.frame, c.row, c.column]).inserted)
            XCTAssertTrue(DotLayout.slotRange(frame: c.frame, total: 20).contains(slot))
        }
    }

    func testEveryDotPictureTheAppCanMakeFitsFiveWideFrames() throws {
        let g = try SkillGraph.loadBundled()
        for skill in g.skills {
            for seed in UInt64(1)...40 {
                let item = try ItemGenerators.make(generator: skill.generator, skillId: skill.id, index: 0, seed: seed)
                guard item.workspace.blocks.isEmpty else { continue }
                let totals = item.workspace.groups.isEmpty ? [item.kind == "countObjects" ? 20 : item.workspace.total] : (item.kind.hasPrefix("compare") ? item.workspace.groups : [item.workspace.total])
                for total in totals {
                    XCTAssertLessThanOrEqual(DotLayout.frameCount(forTotal: total), 2, "\(item.kind) \(total): at most two ten frames")
                    for rows in DotLayout.rowLengths(forTotal: total) { for len in rows { XCTAssertLessThanOrEqual(len, 5) } }
                }
            }
        }
    }
}
