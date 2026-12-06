import SwiftUI

/// A sticker earned for finishing: a die-cut white sticker with one soft clay drawing on it.
/// Each of the twelve catalog ids has its own drawing, made of shapes so nothing needs a licence.
struct StickerView: View {
    var id: String
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().fill(Color.white)
                .overlay(Circle().strokeBorder(LinearGradient(colors: [.white, Theme.tileEdge.opacity(0.55)], startPoint: .top, endPoint: .bottom), lineWidth: size * 0.04))
                .shadow(color: Theme.soilDark.opacity(0.28), radius: size * 0.07, y: size * 0.05)
            Canvas { ctx, canvas in
                let u = min(canvas.width, canvas.height) / 100
                StickerArt.draw(id, in: &ctx, unit: u)
            }
            .frame(width: size * 0.72, height: size * 0.72)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sticker: \(id)")
    }
}

/// The twelve drawings, each on a 100 by 100 grid. Colours come from the meadow palette; none is red-for-wrong.
enum StickerArt {
    static let ink = Theme.ink.opacity(0.85)
    static let coral = Theme.petals[0]
    static let sunny = Theme.petals[2]

    static func draw(_ id: String, in ctx: inout GraphicsContext, unit u: CGFloat) {
        ctx.scaleBy(x: u, y: u)
        switch id {
        case "sun": sun(&ctx)
        case "ladybug": ladybug(&ctx)
        case "rainbow": rainbow(&ctx)
        case "cloud": cloud(&ctx)
        case "star": star(&ctx)
        case "leaf": leaf(&ctx)
        case "tortoise": tortoise(&ctx)
        case "hare": hare(&ctx)
        case "moon": moon(&ctx)
        case "drop": drop(&ctx)
        case "heart": heart(&ctx)
        default: paw(&ctx)
        }
    }

    // MARK: helpers

    private static func fill(_ ctx: inout GraphicsContext, _ path: Path, _ top: Color, _ bottom: Color, edge: Color? = nil) {
        let b = path.boundingRect
        // The edge goes under the fill, so only its outer half shows and overlapping shapes keep one clean outline.
        if let edge { ctx.stroke(path, with: .color(edge), style: StrokeStyle(lineWidth: 4.4, lineJoin: .round)) }
        ctx.fill(path, with: .linearGradient(Gradient(colors: [top, bottom]), startPoint: CGPoint(x: b.midX, y: b.minY), endPoint: CGPoint(x: b.midX, y: b.maxY)))
    }
    private static func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }
    private static func shine(_ ctx: inout GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) {
        ctx.fill(oval(cx, cy, rx, ry), with: .color(.white.opacity(0.55)))
    }
    private static func dot(_ ctx: inout GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ c: Color = ink) {
        ctx.fill(oval(cx, cy, r, r), with: .color(c))
    }
    private static func smile(_ ctx: inout GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat) {
        var p = Path()
        p.move(to: CGPoint(x: cx - w / 2, y: cy))
        p.addQuadCurve(to: CGPoint(x: cx + w / 2, y: cy), control: CGPoint(x: cx, y: cy + w * 0.6))
        ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
    }

    // MARK: drawings

    private static func sun(_ ctx: inout GraphicsContext) {
        for i in 0..<8 {
            var r = ctx
            r.translateBy(x: 50, y: 50)
            r.rotate(by: .degrees(Double(i) * 45))
            r.fill(Path(roundedRect: CGRect(x: -5, y: -46, width: 10, height: 15), cornerRadius: 5), with: .color(Theme.honeyEdge))
        }
        fill(&ctx, oval(50, 50, 28, 28), Color(red: 1, green: 0.88, blue: 0.45), Theme.petals[2], edge: Theme.honeyEdge)
        shine(&ctx, 41, 36, 9, 5)
        dot(&ctx, 41, 50, 3); dot(&ctx, 59, 50, 3)
        dot(&ctx, 35, 58, 4, coral.opacity(0.5)); dot(&ctx, 65, 58, 4, coral.opacity(0.5))
        smile(&ctx, 50, 58, 14)
    }

    private static func ladybug(_ ctx: inout GraphicsContext) {
        fill(&ctx, oval(50, 28, 14, 12), Theme.ink.opacity(0.9), Theme.ink)
        for s in [-1.0, 1.0] {
            var a = Path(); a.move(to: CGPoint(x: 50 + s * 6, y: 20)); a.addQuadCurve(to: CGPoint(x: 50 + s * 15, y: 8), control: CGPoint(x: 50 + s * 8, y: 10))
            ctx.stroke(a, with: .color(ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }
        fill(&ctx, oval(50, 58, 33, 33), Color(red: 1, green: 0.66, blue: 0.62), Color(red: 0.92, green: 0.42, blue: 0.40), edge: Color(red: 0.72, green: 0.30, blue: 0.30))
        var seam = Path(); seam.move(to: CGPoint(x: 50, y: 27)); seam.addLine(to: CGPoint(x: 50, y: 91))
        ctx.stroke(seam, with: .color(ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        for (x, y, r) in [(36.0, 50.0, 5.5), (64.0, 50.0, 5.5), (37.0, 72.0, 5.0), (63.0, 72.0, 5.0)] { dot(&ctx, x, y, r) }
        shine(&ctx, 36, 40, 7, 4)
        dot(&ctx, 45, 27, 2.2, .white); dot(&ctx, 55, 27, 2.2, .white)
    }

    private static func rainbow(_ ctx: inout GraphicsContext) {
        let bands: [Color] = [Theme.petals[0], Color(red: 0.97, green: 0.72, blue: 0.40), Theme.petals[2], Color(red: 0.55, green: 0.80, blue: 0.50), Theme.petals[3]]
        for (i, c) in bands.enumerated() {
            let r = 40 - CGFloat(i) * 6.5
            var p = Path(); p.addArc(center: CGPoint(x: 50, y: 70), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        }
        for x in [20.0, 80.0] { fill(&ctx, cloudPath(cx: x, cy: 76, s: 0.42), .white, Theme.sky, edge: Theme.sky.opacity(0.9)) }
    }

    private static func cloudPath(cx: CGFloat, cy: CGFloat, s: CGFloat) -> Path {
        var p = Path()
        for (dx, dy, r) in [(-22.0, 6.0, 15.0), (-7.0, -8.0, 20.0), (14.0, -3.0, 17.0), (26.0, 8.0, 12.0), (0.0, 10.0, 16.0)] {
            p.addEllipse(in: CGRect(x: cx + (dx - r) * s, y: cy + (dy - r) * s, width: r * 2 * s, height: r * 2 * s))
        }
        return p
    }

    private static func cloud(_ ctx: inout GraphicsContext) {
        fill(&ctx, cloudPath(cx: 50, cy: 54, s: 1.2), Color.white, Color(red: 0.80, green: 0.90, blue: 0.97), edge: Color(red: 0.62, green: 0.80, blue: 0.92))
        dot(&ctx, 42, 56, 2.8); dot(&ctx, 58, 56, 2.8)
        dot(&ctx, 35, 63, 3.6, coral.opacity(0.45)); dot(&ctx, 65, 63, 3.6, coral.opacity(0.45))
        smile(&ctx, 50, 62, 10)
    }

    private static func star(_ ctx: inout GraphicsContext) {
        var p = Path()
        for i in 0..<10 {
            let a = -Double.pi / 2 + Double(i) * .pi / 5
            let r: CGFloat = i % 2 == 0 ? 42 : 20
            let pt = CGPoint(x: 50 + r * CGFloat(cos(a)), y: 53 + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        // A fat round-joined stroke under the fill rounds the star's points.
        ctx.stroke(p, with: .color(Theme.honeyEdge), style: StrokeStyle(lineWidth: 13, lineJoin: .round))
        ctx.stroke(p, with: .color(Theme.petals[2]), style: StrokeStyle(lineWidth: 9, lineJoin: .round))
        fill(&ctx, p, Color(red: 1, green: 0.90, blue: 0.50), Theme.petals[2])
        shine(&ctx, 42, 38, 6, 4)
        dot(&ctx, 43, 55, 2.8); dot(&ctx, 57, 55, 2.8); smile(&ctx, 50, 61, 9)
    }

    private static func leaf(_ ctx: inout GraphicsContext) {
        var p = Path()
        p.move(to: CGPoint(x: 18, y: 84))
        p.addCurve(to: CGPoint(x: 86, y: 16), control1: CGPoint(x: 12, y: 40), control2: CGPoint(x: 50, y: 12))
        p.addCurve(to: CGPoint(x: 18, y: 84), control1: CGPoint(x: 92, y: 56), control2: CGPoint(x: 56, y: 90))
        p.closeSubpath()
        fill(&ctx, p, Theme.leaf, Theme.leafDark, edge: Color(red: 0.18, green: 0.45, blue: 0.24))
        var vein = Path(); vein.move(to: CGPoint(x: 18, y: 84)); vein.addQuadCurve(to: CGPoint(x: 78, y: 24), control: CGPoint(x: 42, y: 56))
        ctx.stroke(vein, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for (a, b, c, d) in [(36.0, 66.0, 36.0, 48.0), (50.0, 52.0, 52.0, 36.0), (28.0, 74.0, 46.0, 70.0), (44.0, 60.0, 62.0, 58.0)] {
            var v = Path(); v.move(to: CGPoint(x: a, y: b)); v.addLine(to: CGPoint(x: c, y: d))
            ctx.stroke(v, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private static func tortoise(_ ctx: inout GraphicsContext) {
        let skin = Color(red: 0.74, green: 0.86, blue: 0.52)
        for x in [26.0, 66.0] { fill(&ctx, oval(x + 4, 76, 8, 9), skin, skin) }
        fill(&ctx, oval(84, 52, 12, 11), skin, Color(red: 0.62, green: 0.78, blue: 0.42), edge: Color(red: 0.42, green: 0.60, blue: 0.30))
        dot(&ctx, 88, 50, 2.4); smile(&ctx, 86, 57, 6)
        fill(&ctx, Path { p in
            p.move(to: CGPoint(x: 12, y: 76)); p.addCurve(to: CGPoint(x: 74, y: 76), control1: CGPoint(x: 12, y: 14), control2: CGPoint(x: 74, y: 14)); p.closeSubpath()
        }, Theme.leaf, Theme.leafDark, edge: Color(red: 0.18, green: 0.45, blue: 0.24))
        for (x, y) in [(43.0, 38.0), (28.0, 56.0), (58.0, 56.0)] {
            ctx.fill(oval(x, y, 7, 6), with: .color(Color(red: 0.84, green: 0.94, blue: 0.70).opacity(0.85)))
        }
        shine(&ctx, 30, 36, 8, 4)
    }

    private static func hare(_ ctx: inout GraphicsContext) {
        let fur = Color(red: 0.97, green: 0.88, blue: 0.74), shade = Color(red: 0.90, green: 0.74, blue: 0.56)
        for (x, a) in [(36.0, -8.0), (64.0, 8.0)] {
            var r = ctx; r.translateBy(x: x, y: 30); r.rotate(by: .degrees(a))
            fill(&r, oval(0, 0, 9, 26), fur, shade, edge: Color(red: 0.76, green: 0.58, blue: 0.40))
            r.fill(oval(0, 2, 4, 18), with: .color(coral.opacity(0.45)))
        }
        fill(&ctx, oval(50, 66, 31, 27), fur, shade, edge: Color(red: 0.76, green: 0.58, blue: 0.40))
        shine(&ctx, 38, 54, 8, 4)
        dot(&ctx, 40, 64, 3.2); dot(&ctx, 60, 64, 3.2)
        dot(&ctx, 31, 74, 4.5, coral.opacity(0.45)); dot(&ctx, 69, 74, 4.5, coral.opacity(0.45))
        fill(&ctx, oval(50, 71, 3.6, 2.8), coral, coral)
        smile(&ctx, 50, 75, 10)
    }

    private static func moon(_ ctx: inout GraphicsContext) {
        var p = Path()
        p.addArc(center: CGPoint(x: 50, y: 50), radius: 38, startAngle: .degrees(-70), endAngle: .degrees(70), clockwise: true)
        p.addArc(center: CGPoint(x: 66, y: 50), radius: 32, startAngle: .degrees(70), endAngle: .degrees(-70), clockwise: false)
        p.closeSubpath()
        fill(&ctx, p, Color(red: 1, green: 0.92, blue: 0.62), Theme.petals[2], edge: Theme.honeyEdge)
        shine(&ctx, 30, 40, 4, 8)
        var s = Path()
        for i in 0..<8 {
            let a = -Double.pi / 2 + Double(i) * .pi / 4
            let r: CGFloat = i % 2 == 0 ? 9 : 3.6
            let pt = CGPoint(x: 74 + r * CGFloat(cos(a)), y: 30 + r * CGFloat(sin(a)))
            if i == 0 { s.move(to: pt) } else { s.addLine(to: pt) }
        }
        s.closeSubpath()
        ctx.fill(s, with: .color(Theme.petals[2]))
    }

    private static func drop(_ ctx: inout GraphicsContext) {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 10))
        p.addCurve(to: CGPoint(x: 20, y: 64), control1: CGPoint(x: 42, y: 30), control2: CGPoint(x: 20, y: 44))
        p.addArc(center: CGPoint(x: 50, y: 64), radius: 30, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        p.addCurve(to: CGPoint(x: 50, y: 10), control1: CGPoint(x: 80, y: 44), control2: CGPoint(x: 58, y: 30))
        p.closeSubpath()
        fill(&ctx, p, Color(red: 0.70, green: 0.88, blue: 0.97), Color(red: 0.38, green: 0.66, blue: 0.88), edge: Color(red: 0.30, green: 0.55, blue: 0.76))
        shine(&ctx, 37, 62, 5, 11)
        dot(&ctx, 44, 66, 2.6); dot(&ctx, 58, 66, 2.6); smile(&ctx, 51, 73, 8)
    }

    private static func heart(_ ctx: inout GraphicsContext) {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 86))
        p.addCurve(to: CGPoint(x: 10, y: 38), control1: CGPoint(x: 20, y: 66), control2: CGPoint(x: 8, y: 56))
        p.addCurve(to: CGPoint(x: 50, y: 28), control1: CGPoint(x: 12, y: 16), control2: CGPoint(x: 44, y: 12))
        p.addCurve(to: CGPoint(x: 90, y: 38), control1: CGPoint(x: 56, y: 12), control2: CGPoint(x: 88, y: 16))
        p.addCurve(to: CGPoint(x: 50, y: 86), control1: CGPoint(x: 92, y: 56), control2: CGPoint(x: 80, y: 66))
        p.closeSubpath()
        fill(&ctx, p, Color(red: 1, green: 0.70, blue: 0.66), Color(red: 0.94, green: 0.48, blue: 0.46), edge: Color(red: 0.78, green: 0.36, blue: 0.38))
        shine(&ctx, 29, 36, 8, 5)
        dot(&ctx, 40, 52, 2.8); dot(&ctx, 60, 52, 2.8); smile(&ctx, 50, 58, 9)
    }

    private static func paw(_ ctx: inout GraphicsContext) {
        let top = Color(red: 0.88, green: 0.70, blue: 0.52), bottom = Color(red: 0.72, green: 0.52, blue: 0.34)
        for (x, y, rx, ry) in [(24.0, 44.0, 9.0, 12.0), (41.0, 28.0, 9.0, 12.0), (59.0, 28.0, 9.0, 12.0), (76.0, 44.0, 9.0, 12.0)] {
            fill(&ctx, oval(x, y, rx, ry), top, bottom)
        }
        fill(&ctx, Path { p in
            p.move(to: CGPoint(x: 50, y: 46))
            p.addCurve(to: CGPoint(x: 74, y: 74), control1: CGPoint(x: 62, y: 46), control2: CGPoint(x: 74, y: 62))
            p.addCurve(to: CGPoint(x: 50, y: 80), control1: CGPoint(x: 74, y: 84), control2: CGPoint(x: 62, y: 80))
            p.addCurve(to: CGPoint(x: 26, y: 74), control1: CGPoint(x: 38, y: 80), control2: CGPoint(x: 26, y: 84))
            p.addCurve(to: CGPoint(x: 50, y: 46), control1: CGPoint(x: 26, y: 62), control2: CGPoint(x: 38, y: 46))
        }, top, bottom)
        shine(&ctx, 42, 58, 7, 4)
    }
}
