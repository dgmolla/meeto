import SwiftUI
import MeadowEngine

/// The flower that grows because the day was finished, drawn in soft clay on a 90 by 132 grid.
/// Stage 0 is a seed in the soil, stages 1 to 4 are a sprout, two leaves, a green bud and a bud showing colour,
/// and the top stage is in bloom.
struct GrowingFlower: View {
    var stage: Int
    var petal: Color = Theme.petals[0]

    var body: some View {
        let top = Rewards.flowerStages
        let s = max(0, min(stage, top))
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 90, y: size.height / 132)
            GrowingFlowerArt.draw(stage: s, top: top, petal: petal, in: &ctx)
        }
        .frame(width: 90, height: 132)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s == top ? "A flower in bloom" : (s == 0 ? "A seed" : "A flower growing"))
    }
}

enum GrowingFlowerArt {
    private static let ground: CGFloat = 122
    /// Stem heights per stage; the top stage is as tall as the one before so the bloom sits where the bud was.
    private static let stemHeights: [CGFloat] = [0, 20, 44, 62, 76, 76]

    static func draw(stage s: Int, top: Int, petal: Color, in ctx: inout GraphicsContext) {
        mound(&ctx)
        if s == 0 { seed(&ctx); return }
        let h = stemHeights[min(s, stemHeights.count - 1)]
        let tip = CGPoint(x: 45, y: ground - 4 - h)
        stem(&ctx, from: CGPoint(x: 45, y: ground - 4), to: tip)
        if s == 1 {
            leaf(&ctx, at: CGPoint(x: 45, y: tip.y + 4), angle: -50, length: 13)
            leaf(&ctx, at: CGPoint(x: 45, y: tip.y + 4), angle: 50, length: 13)
            return
        }
        leaf(&ctx, at: CGPoint(x: 45, y: ground - 4 - h * 0.35), angle: -62, length: 22)
        leaf(&ctx, at: CGPoint(x: 45, y: ground - 4 - h * 0.58), angle: 62, length: 20)
        switch s {
        case 2: leaf(&ctx, at: CGPoint(x: 45, y: tip.y + 5), angle: -30, length: 11); leaf(&ctx, at: CGPoint(x: 45, y: tip.y + 5), angle: 30, length: 11)
        case 3: bud(&ctx, at: tip, size: 11, tint: nil)
        case 4: bud(&ctx, at: tip, size: 15, tint: petal)
        default: bloom(&ctx, at: CGPoint(x: tip.x, y: tip.y - 2), petal: petal)
        }
    }

    private static func mound(_ ctx: inout GraphicsContext) {
        let r = CGRect(x: 10, y: ground - 8, width: 70, height: 16)
        ctx.fill(Path(ellipseIn: r.offsetBy(dx: 0, dy: 3)), with: .color(Theme.soilDark.opacity(0.35)))
        ctx.fill(Path(ellipseIn: r), with: .linearGradient(Gradient(colors: [Color(red: 0.74, green: 0.55, blue: 0.36), Theme.soilDark]), startPoint: CGPoint(x: 45, y: r.minY), endPoint: CGPoint(x: 45, y: r.maxY)))
        ctx.fill(Path(ellipseIn: CGRect(x: 18, y: ground - 6, width: 30, height: 4)), with: .color(.white.opacity(0.22)))
    }

    private static func seed(_ ctx: inout GraphicsContext) {
        var r = ctx
        r.translateBy(x: 45, y: ground - 10); r.rotate(by: .degrees(-18))
        let shape = Path(ellipseIn: CGRect(x: -10, y: -7, width: 20, height: 14))
        r.fill(shape, with: .linearGradient(Gradient(colors: [Color(red: 0.62, green: 0.46, blue: 0.28), Color(red: 0.42, green: 0.30, blue: 0.18)]), startPoint: CGPoint(x: 0, y: -7), endPoint: CGPoint(x: 0, y: 7)))
        r.fill(Path(ellipseIn: CGRect(x: -6, y: -5, width: 8, height: 3)), with: .color(.white.opacity(0.35)))
    }

    private static func stem(_ ctx: inout GraphicsContext, from a: CGPoint, to b: CGPoint) {
        var p = Path(); p.move(to: a); p.addQuadCurve(to: b, control: CGPoint(x: 41, y: (a.y + b.y) / 2))
        ctx.stroke(p, with: .color(Theme.leafDark), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        ctx.stroke(p, with: .color(.white.opacity(0.28)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    /// A leaf pointing `angle` degrees from straight up, pointed at its tip and rounded at the root, with a centre vein.
    private static func leaf(_ ctx: inout GraphicsContext, at root: CGPoint, angle: Double, length l: CGFloat) {
        var r = ctx
        r.translateBy(x: root.x, y: root.y); r.rotate(by: .degrees(angle))
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 0, y: -l), control1: CGPoint(x: l * 0.5, y: -l * 0.15), control2: CGPoint(x: l * 0.34, y: -l * 0.8))
        p.addCurve(to: .zero, control1: CGPoint(x: -l * 0.34, y: -l * 0.8), control2: CGPoint(x: -l * 0.5, y: -l * 0.15))
        r.fill(p, with: .linearGradient(Gradient(colors: [Color(red: 0.60, green: 0.84, blue: 0.48), Theme.leaf]), startPoint: CGPoint(x: 0, y: -l), endPoint: .zero))
        var v = Path(); v.move(to: .zero); v.addLine(to: CGPoint(x: 0, y: -l * 0.8))
        r.stroke(v, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
    }

    private static func bud(_ ctx: inout GraphicsContext, at tip: CGPoint, size w: CGFloat, tint: Color?) {
        let body = Path(ellipseIn: CGRect(x: tip.x - w / 2, y: tip.y - w * 1.25, width: w, height: w * 1.45))
        if let tint {
            ctx.fill(body, with: .linearGradient(Gradient(colors: [tint.opacity(0.6), tint]), startPoint: CGPoint(x: tip.x, y: tip.y - w * 1.25), endPoint: CGPoint(x: tip.x, y: tip.y)))
            for side in [-1.0, 1.0] { leaf(&ctx, at: CGPoint(x: tip.x, y: tip.y + 1), angle: side * 28, length: w * 1.1) }
        } else {
            ctx.fill(body, with: .linearGradient(Gradient(colors: [Color(red: 0.62, green: 0.85, blue: 0.50), Theme.leaf]), startPoint: CGPoint(x: tip.x, y: tip.y - w * 1.25), endPoint: CGPoint(x: tip.x, y: tip.y)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: tip.x - w * 0.28, y: tip.y - w * 1.05, width: w * 0.22, height: w * 0.45)), with: .color(.white.opacity(0.45)))
    }

    private static func bloom(_ ctx: inout GraphicsContext, at c: CGPoint, petal: Color) {
        let count = 8
        for i in 0..<count {
            var r = ctx
            r.translateBy(x: c.x, y: c.y); r.rotate(by: .degrees(Double(i) * 360 / Double(count)))
            let p = Path(ellipseIn: CGRect(x: -7.5, y: -26, width: 15, height: 22))
            // Solid first, so the stem never shows through a petal; the pale tip is laid over it.
            r.fill(p, with: .color(petal))
            r.fill(p, with: .linearGradient(Gradient(colors: [.white.opacity(0.28), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: -26), endPoint: CGPoint(x: 0, y: -4)))
            r.stroke(p, with: .color(.white.opacity(0.35)), lineWidth: 1)
        }
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20)), with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.90, blue: 0.5), Theme.butter]), startPoint: CGPoint(x: c.x, y: c.y - 10), endPoint: CGPoint(x: c.x, y: c.y + 10)))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 7, width: 6, height: 4)), with: .color(.white.opacity(0.6)))
        for (dx, dy) in [(3.0, 2.0), (-2.0, 4.0), (4.0, -3.0)] {
            ctx.fill(Path(ellipseIn: CGRect(x: c.x + dx - 1, y: c.y + dy - 1, width: 2, height: 2)), with: .color(Theme.honeyEdge.opacity(0.7)))
        }
    }
}

/// A small flower from an earlier bloom, standing in the meadow behind today's.
struct EarlierBloom: View {
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 40, y: size.height / 52)
            var stem = Path(); stem.move(to: CGPoint(x: 20, y: 50)); stem.addLine(to: CGPoint(x: 20, y: 22))
            ctx.stroke(stem, with: .color(Theme.leafDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            for side in [-1.0, 1.0] {
                var r = ctx; r.translateBy(x: 20, y: 40); r.rotate(by: .degrees(side * 60))
                r.fill(Path(ellipseIn: CGRect(x: -3, y: -10, width: 6, height: 11)), with: .color(Theme.leaf))
            }
            for i in 0..<6 {
                var r = ctx; r.translateBy(x: 20, y: 16); r.rotate(by: .degrees(Double(i) * 60))
                r.fill(Path(ellipseIn: CGRect(x: -5, y: -14, width: 10, height: 13)), with: .color(color))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: 14, y: 10, width: 12, height: 12)), with: .color(Theme.butter))
        }
        .frame(width: 30, height: 39)
        .accessibilityHidden(true)
    }
}

/// One pass of petals falling behind the Done card, then gone. It draws nothing under Reduce Motion.
struct PetalPass: View {
    private static let count = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fallen = false

    var body: some View {
        GeometryReader { geo in
            if !reduceMotion {
                ZStack {
                    ForEach(0..<Self.count, id: \.self) { i in
                        grain(i, in: geo.size)
                    }
                }
                .task {
                    try? await Task.sleep(nanoseconds: UInt64(Motion.petalWait * 1e9))
                    fallen = true
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func grain(_ i: Int, in size: CGSize) -> some View {
        let x: CGFloat = CGFloat((i * 37) % 100) / 100 * size.width
        let sway: CGFloat = 14 + CGFloat(i % 4) * 8
        let drift: CGFloat = i % 2 == 0 ? sway : -sway
        let turn: Double = fallen ? Double(160 + i * 20) : Double(i * 25)
        let seconds: Double = 2.2 + Double(i % 5) * 0.2
        return Ellipse().fill(Theme.petals[i % Theme.petals.count]).frame(width: 9, height: 13)
            .rotationEffect(.degrees(turn))
            .position(x: x + (fallen ? drift : 0), y: fallen ? size.height + 20 : -20)
            .opacity(fallen ? 0 : 1)
            .animation(.easeIn(duration: seconds).delay(Double(i) * 0.12), value: fallen)
    }
}
