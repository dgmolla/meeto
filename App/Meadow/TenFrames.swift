import SwiftUI
import MeadowEngine

/// Dots in rows of five, two rows to a ten frame, a second frame past ten (`DotLayout` says where each one goes).
/// A faint divider between the rows keeps "five and three more" easy to see at a glance.
struct TenFrames<Cell: View>: View {
    var total: Int
    var cell: CGSize
    var spacing: CGFloat = 4
    @ViewBuilder var content: (Int) -> Cell

    static var framePadding: CGFloat { 6 }
    static var dividerHeight: CGFloat { 1.5 }
    static var frameGap: CGFloat { 10 }

    /// Where a slot's cell sits, from the top-left of the first frame: the one place the frames' sizes are worked out, so a dot sliding between
    /// slots starts from where the layout below really puts them. `slot` may lie past `total`, in the frame's free cells.
    static func origin(ofSlot slot: Int, cell: CGSize, spacing: CGFloat = 4) -> CGPoint {
        let frame = slot / DotLayout.perFrame, inFrame = slot % DotLayout.perFrame
        let row = inFrame / DotLayout.perRow, column = inFrame % DotLayout.perRow
        let frameHeight = framePadding * 2 + cell.height * 2 + dividerHeight
        return CGPoint(x: framePadding + CGFloat(column) * (cell.width + spacing),
                       y: CGFloat(frame) * (frameHeight + frameGap) + framePadding + CGFloat(row) * (cell.height + dividerHeight))
    }

    var body: some View {
        VStack(spacing: Self.frameGap) {
            ForEach(0..<DotLayout.frameCount(forTotal: total), id: \.self) { frame in
                let slots = DotLayout.slotRange(frame: frame, total: total)
                VStack(spacing: 0) {
                    row(slots, 0)
                    Rectangle().fill(Theme.tileEdge.opacity(0.7)).frame(height: Self.dividerHeight).padding(.horizontal, 2)   // the divider between the fives
                    row(slots, 1)
                }
                .padding(Self.framePadding)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.55)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.tileEdge.opacity(0.8), lineWidth: 1.5))
                // An earlier frame draws over a later one, so a dot waiting in the later frame but drawn in an earlier slot is not washed by it.
                .zIndex(Double(-frame))
            }
        }
    }

    private func row(_ slots: Range<Int>, _ r: Int) -> some View {
        let start = slots.lowerBound + r * DotLayout.perRow
        return HStack(spacing: spacing) {
            ForEach(0..<DotLayout.perRow, id: \.self) { c in
                let slot = start + c
                if slots.contains(slot) { content(slot).frame(width: cell.width, height: cell.height) }
                else { Color.clear.frame(width: cell.width, height: cell.height) }   // keeps every row exactly five wide
            }
        }
    }
}
