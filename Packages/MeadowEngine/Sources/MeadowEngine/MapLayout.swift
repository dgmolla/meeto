import Foundation

/// Where each flower of the home map stands: one trail through every skill in the order of skills.json (the order
/// `todaySkill` scans), switching between a left and a right column. Pure and tested; the view draws what this says: the stops, the trail's two ends and where the "More to grow" sign stands.
///
/// The first skill is at the bottom and the last at the top, so the kid grows upward. A stop is a flower with its
/// name on a plant marker in front of it. Stops in the same column are two apart, so spacing is measured from the
/// tallest name: a stop never touches the stop two below it, and stops in different columns never share a column.
public struct MapLayout {
    public struct Stop {
        public let index: Int
        /// The middle of the soil bed, on the trail.
        public let base: CGPoint
        /// The flower art, with the room above it that today's tab takes.
        public let art: CGRect
        /// The plant marker that carries the name, in front of the flower.
        public let label: CGRect
        /// Lines the name needs at its width, not clamped: a name that needs more than `nameLines` is a layout bug the tests catch.
        public let lines: Int
    }

    public let size: CGSize
    public let stops: [Stop]
    public let spacing: CGFloat
    /// The middle of the "More to grow" sign, centred above the last stop and below the fade under the top controls.
    public let signCenter: CGPoint
    /// The widest a name may be, which the view gives its text.
    public let labelWidth: CGFloat

    // Sizes in points at the default text size. Text sizes scale with `textScale`; the flower art does not.
    public static let artSize = CGSize(width: 74, height: 96)
    public static let tabHeight: CGFloat = 28
    public static let minSpacing: CGFloat = 86
    public static let maxColumn: CGFloat = 500
    public static let leftColumn: CGFloat = 0.27
    public static let rightColumn: CGFloat = 0.73
    public static let nameSize: CGFloat = 14
    public static let nameLines = 3
    /// The marker's text is padded this much on each side and above and below.
    public static let labelPad = CGSize(width: 10, height: 4)
    /// How far the marker's top sits below the middle of the bed: the stake shows between them.
    public static let markerDrop: CGFloat = 14
    /// The scene fades out across this band at its top, under the greeting and the buttons: clear down to `fadeClear`, fully drawn from `fadeFull`.
    /// The sign and the end of the trail stand below it, so scrolled to the top they are seen.
    public static let fadeClear: CGFloat = 20
    public static let fadeFull: CGFloat = 70
    public static let signHeight: CGFloat = 30
    public static let topMargin: CGFloat = fadeFull + 12 + signHeight + 12
    public static let bottomMargin: CGFloat = 40

    /// `textScale` is the text size relative to the default: 1 at the default, 23/17 (about 1.35) at xxxLarge, the largest the home allows.
    public static func make(names: [String], width: CGFloat, textScale: CGFloat) -> MapLayout {
        let scale = max(textScale, 1)
        let column = min(width, maxColumn)
        let origin = (width - column) / 2
        let xs = [origin + column * leftColumn, origin + column * rightColumn]
        // 126 pt at the default, 130% of it at the largest size; never wider than the gap between the columns
        // leaves, nor past the screen edge from the left column.
        let wanted = 126 * min(scale, 1.3)
        let labelWidth = max(60, min(wanted, xs[1] - xs[0] - 8, 2 * (xs[0] - 8)))
        let lineHeight = (nameSize * scale * 1.2).rounded(.up)

        struct Measured { let width: CGFloat; let lines: Int }
        let measured: [Measured] = names.map { name in
            let (lines, textWidth) = wrap(name, within: labelWidth - 2 * labelPad.width, fontSize: nameSize * scale)
            return Measured(width: min(labelWidth, textWidth + 2 * labelPad.width), lines: lines)
        }
        func labelHeight(_ lines: Int) -> CGFloat { CGFloat(min(lines, nameLines)) * lineHeight + 2 * labelPad.height }
        let tallest = measured.map { tabHeight + artSize.height + markerDrop + labelHeight($0.lines) }.max() ?? 0
        let spacing = max(minSpacing, ((tallest + 8) / 2).rounded(.up))

        let count = names.count
        let tallestLabel = measured.map { labelHeight($0.lines) }.max() ?? 0
        let firstBase = topMargin + tabHeight + artSize.height   // the last stop's base, at the top
        let height = firstBase + CGFloat(max(count - 1, 0)) * spacing + markerDrop + tallestLabel + bottomMargin
        let stops = (0..<count).map { i -> Stop in
            let rowsAbove: CGFloat = CGFloat(count - 1 - i)
            let base = CGPoint(x: xs[i % 2], y: firstBase + rowsAbove * spacing)
            let m = measured[i]
            let artTop: CGFloat = base.y - artSize.height - tabHeight
            let artW: CGFloat = artSize.width
            let artH: CGFloat = artSize.height + tabHeight
            let art = CGRect(origin: CGPoint(x: base.x - artW / 2, y: artTop), size: CGSize(width: artW, height: artH))
            let labelTop: CGFloat = base.y + markerDrop
            let label = CGRect(origin: CGPoint(x: base.x - m.width / 2, y: labelTop), size: CGSize(width: m.width, height: labelHeight(m.lines)))
            return Stop(index: i, base: base, art: art, label: label, lines: m.lines)
        }
        let sign = CGPoint(x: width / 2, y: fadeFull + 12 + signHeight / 2)
        return MapLayout(size: CGSize(width: width, height: height), stops: stops, spacing: spacing, signCenter: sign, labelWidth: labelWidth)
    }

    /// The trail's points from the bottom of the scene to the sign: it comes up from the hills, passes every stop
    /// (moved down by `lift` on a tall screen) and leaves toward the sign.
    public func trail(sceneHeight: CGFloat, lift: CGFloat) -> [CGPoint] {
        [CGPoint(x: size.width / 2, y: sceneHeight)]
            + stops.map { CGPoint(x: $0.base.x, y: $0.base.y + lift) }
            + [CGPoint(x: signCenter.x, y: signCenter.y + Self.signHeight / 2)]
    }

    /// Greedy word wrap with a width estimate of 0.6 em per character, which errs wide for rounded heavy type.
    /// Returns the lines needed and the widest line.
    static func wrap(_ text: String, within limit: CGFloat, fontSize: CGFloat) -> (lines: Int, width: CGFloat) {
        let char = fontSize * 0.6
        var lines = 1, current: CGFloat = 0, widest: CGFloat = 0
        for word in text.split(separator: " ") {
            let w = CGFloat(word.count) * char
            let next = current == 0 ? w : current + char + w
            if next <= limit || current == 0 {
                current = next
            } else {
                widest = max(widest, current)
                lines += 1
                current = w
            }
        }
        return (lines, max(widest, current))
    }
}
