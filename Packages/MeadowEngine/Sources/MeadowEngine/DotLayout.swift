import Foundation

/// Where each dot of a counting picture sits: rows of five, two rows to a ten frame, a second frame past ten.
/// Five and ten are what kids learn to see at a glance ("five and three more"), so no picture uses any other row length.
/// Pure and tested; the views only draw what this says.
public enum DotLayout {
    public static let perRow = 5
    public static let perFrame = 10

    public struct Cell: Equatable {
        public let frame: Int
        public let row: Int
        public let column: Int
    }

    /// The frame, row and column of a dot, counting from the top left of the first frame.
    public static func cell(forSlot slot: Int) -> Cell {
        Cell(frame: slot / perFrame, row: (slot % perFrame) / perRow, column: slot % perRow)
    }

    /// How many ten frames a picture of `total` dots needs.
    public static func frameCount(forTotal total: Int) -> Int { total <= 0 ? 0 : (total + perFrame - 1) / perFrame }

    /// The slots that belong to one frame.
    public static func slotRange(frame: Int, total: Int) -> Range<Int> {
        let start = frame * perFrame
        return start..<min(start + perFrame, max(total, start))
    }

    /// The length of each row, frame by frame: every row is five long except a last, partly filled one.
    public static func rowLengths(forTotal total: Int) -> [[Int]] {
        (0..<frameCount(forTotal: total)).map { f in
            let n = slotRange(frame: f, total: total).count
            return n > perRow ? [perRow, n - perRow] : [n]
        }
    }
}
