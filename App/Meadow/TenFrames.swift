import SwiftUI
import MeadowEngine

/// Dots in rows of five, two rows to a ten frame, a second frame past ten (`DotLayout` says where each one goes).
/// A faint divider between the rows keeps "five and three more" easy to see at a glance.
struct TenFrames<Cell: View>: View {
    var total: Int
    var cell: CGSize
    var spacing: CGFloat = 4
    @ViewBuilder var content: (Int) -> Cell

    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<DotLayout.frameCount(forTotal: total), id: \.self) { frame in
                let slots = DotLayout.slotRange(frame: frame, total: total)
                VStack(spacing: 0) {
                    row(slots, 0)
                    Rectangle().fill(Theme.tileEdge.opacity(0.7)).frame(height: 1.5).padding(.horizontal, 2)   // the divider between the fives
                    row(slots, 1)
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.55)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.tileEdge.opacity(0.8), lineWidth: 1.5))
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
