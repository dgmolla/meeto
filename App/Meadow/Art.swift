import SwiftUI

/// One rolling hill crest, filled to the bottom of its frame.
struct HillShape: Shape {
    var offset: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: 0, y: h))
        p.addCurve(to: CGPoint(x: w, y: h * 0.45),
                   control1: CGPoint(x: w * (0.25 + offset * 0.1), y: -h * 0.1),
                   control2: CGPoint(x: w * (0.65 - offset * 0.1), y: h * 0.9))
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

/// Rolling hills along the bottom of kid screens: three layers, each lit from the top with a soft crest.
/// The problem area itself stays plain.
struct Hills: View {
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                hill(height: 150, offset: 0.0, top: Theme.hillLight, base: Theme.hillFar)
                hill(height: 110, offset: 0.4, top: Theme.hillFar, base: Theme.hillMid)
                hill(height: 70, offset: 0.8, top: Theme.hillMid, base: Theme.hillNear)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func hill(height: CGFloat, offset: Double, top: Color, base: Color) -> some View {
        HillShape(offset: offset)
            .fill(LinearGradient(colors: [top, base], startPoint: .top, endPoint: .bottom))
            .overlay(HillShape(offset: offset).stroke(Color.white.opacity(0.7), lineWidth: 3).mask(
                LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)))
            .overlay(HillShape(offset: offset).fill(LinearGradient(colors: [Theme.leafDark.opacity(0.14), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45))))
            .frame(height: height)
    }
}

/// A clear petal wing in the bee's 200-unit drawing box: pointed at its root, round at its tip, turned about the root.
private struct BeeWing: Shape {
    var root: CGPoint
    var length: CGFloat
    var width: CGFloat
    var angle: Double
    func path(in _: CGRect) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 0, y: -length), control1: CGPoint(x: width * 0.8, y: -length * 0.25), control2: CGPoint(x: width * 0.62, y: -length))
        p.addCurve(to: .zero, control1: CGPoint(x: -width * 0.62, y: -length), control2: CGPoint(x: -width * 0.8, y: -length * 0.25))
        p.closeSubpath()
        let t = CGAffineTransform(translationX: root.x, y: root.y).rotated(by: angle * .pi / 180)
        return p.applying(t)
    }
}

/// The guide: a round, friendly bee with four clear petal wings, shiny bead eyes and flower-bud antennae.
/// It is drawn in a 200-unit box and scaled to `size`. It speaks the tutor lines.
/// With `animated` it hovers, flutters its wings and now and then blinks; Reduce Motion stops all three at once.
/// The small bees on the meadow's flowers pass `animated: false`, so a grown meadow does not redraw dozens of bees.
struct GuideView: View {
    var size: CGFloat = 52
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false
    @State private var flutter = false
    @State private var blink = false

    private var moving: Bool { animated && !reduceMotion }
    private let box: CGFloat = 200
    private let butterHi = Color(red: 1, green: 0.89, blue: 0.5)
    private let wingHi = Color.white
    private let wingLo = Color(red: 0.827, green: 0.922, blue: 0.973)
    private let wingRim = Color(red: 0.72, green: 0.86, blue: 0.93)

    var body: some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.11)).frame(width: 88, height: 12).position(x: 100, y: 186)
            Group {
                wings
                antennae
                body_
                face
            }
            .offset(y: moving ? (hover ? -5 : 5) : 0)
            .animation(moving ? Motion.loop(Motion.hoverDuration) : nil, value: hover)
        }
        .frame(width: box, height: box)
        .offset(y: -14)
        .scaleEffect(size / box)
        .frame(width: size, height: size)
        .onChange(of: moving) { now in if !now { hover = false; flutter = false; blink = false } }
        .task(id: moving) {
            guard moving else { return }
            // The loops start once the bee has arrived: a repeating animation begun while a sheet is still sliding
            // the bee into place pulls the wings away from the body.
            do { try await Task.sleep(nanoseconds: UInt64(Motion.arrivalWait * 1e9)) } catch { return }
            hover = true; flutter = true
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: UInt64(Double.random(in: Motion.blinkGap) * 1e9)) } catch { return }
                withAnimation(Motion.blink(closing: true)) { blink = true }
                try? await Task.sleep(nanoseconds: UInt64(Motion.blinkHold * 1e9))
                withAnimation(Motion.blink(closing: false)) { blink = false }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your guide, a bee")
    }

    /// Four wings in two pairs, as a real bee has them. Each side's two wings flutter together, turning about the
    /// body end of the pair; the hind wing is drawn first so the fore wing overlaps it.
    private var wings: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                ZStack {
                    wing(root: CGPoint(x: 100 + side * 24, y: 112), length: 62, width: 42, angle: side * 112)
                    wing(root: CGPoint(x: 100 + side * 20, y: 100), length: 84, width: 52, angle: side * 58)
                }
                .rotationEffect(.degrees(moving ? (flutter ? side * 7 : side * -3) : 0), anchor: UnitPoint(x: (100 + side * 22) / box, y: 106 / box))
                .animation(moving ? Motion.loop(Motion.wingBeat) : nil, value: flutter)
            }
        }
    }

    private func wing(root: CGPoint, length: CGFloat, width: CGFloat, angle: Double) -> some View {
        let shape = BeeWing(root: root, length: length, width: width, angle: angle)
        // The path is already turned and placed in the box, so the fade is given as points in the box: white at
        // the tip, blue at the root.
        let a = angle * .pi / 180
        let tip = UnitPoint(x: (root.x + length * CGFloat(sin(a))) / box, y: (root.y - length * CGFloat(cos(a))) / box)
        let base = UnitPoint(x: root.x / box, y: root.y / box)
        return ZStack {
            shape.fill(LinearGradient(colors: [wingHi.opacity(0.96), wingLo.opacity(0.78)], startPoint: tip, endPoint: base))
            shape.stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            Path { p in
                p.move(to: CGPoint(x: 0, y: -10)); p.addLine(to: CGPoint(x: 0, y: -length * 0.66))
            }
            .applying(CGAffineTransform(translationX: root.x, y: root.y).rotated(by: angle * .pi / 180))
            .stroke(wingRim, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }

    private func line(_ points: [(CGFloat, CGFloat)], width: CGFloat, color: Color = Theme.ink) -> some View {
        Path { p in
            p.move(to: CGPoint(x: points[0].0, y: points[0].1))
            p.addQuadCurve(to: CGPoint(x: points[2].0, y: points[2].1), control: CGPoint(x: points[1].0, y: points[1].1))
        }
        .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// Antennae end in a coral five-petal bud with a butter centre, the meadow's own colours.
    private var antennae: some View {
        ZStack {
            line([(88, 74), (84, 50), (70, 38)], width: 6.5)
            line([(112, 74), (116, 50), (130, 38)], width: 6.5)
            bud(at: CGPoint(x: 70, y: 38))
            bud(at: CGPoint(x: 130, y: 38))
        }
    }

    private func bud(at c: CGPoint) -> some View {
        ZStack {
            ForEach(0..<5, id: \.self) { i in
                let a = Double(i) / 5 * 2 * .pi - .pi / 2
                Circle().fill(Theme.petals[0]).frame(width: 8.8, height: 8.8)
                    .position(x: c.x + 5.4 * CGFloat(cos(a)), y: c.y + 5.4 * CGFloat(sin(a)))
            }
            Circle().fill(butterHi).frame(width: 6.4, height: 6.4).position(x: c.x, y: c.y)
        }
    }

    /// The round body: warm butter, lit from the top, with its two stripes drawn inside it so they can never leave it.
    private var body_: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [butterHi, Theme.butter], startPoint: .top, endPoint: .bottom))
            line([(30, 140), (100, 162), (170, 140)], width: 14, color: Theme.ink.opacity(0.82)).offset(x: -48, y: -68)
            line([(30, 166), (100, 188), (170, 166)], width: 14, color: Theme.ink.opacity(0.82)).offset(x: -48, y: -68)
            Ellipse().fill(Color.white.opacity(0.45)).frame(width: 32, height: 16).rotationEffect(.degrees(-30)).offset(x: -22, y: -30)
        }
        .frame(width: 104, height: 104)
        .clipShape(Circle())
        .overlay(Circle().stroke(Theme.ink.opacity(0.14), lineWidth: 2))
        .position(x: 100, y: 120)
    }

    private var face: some View {
        ZStack {
            eye.position(x: 83, y: 110)
            eye.position(x: 117, y: 110)
            Circle().fill(Theme.petals[0].opacity(0.45)).frame(width: 16).position(x: 66, y: 128)
            Circle().fill(Theme.petals[0].opacity(0.45)).frame(width: 16).position(x: 134, y: 128)
            line([(92, 130), (100, 137), (108, 130)], width: 4.5)
        }
    }

    /// A shiny bead: round and dark, with a big and a small catchlight.
    private var eye: some View {
        ZStack {
            Ellipse().fill(Theme.ink).frame(width: 20, height: 24)
            Circle().fill(Color.white).frame(width: 7.2).offset(x: 3.4, y: -4.4)
            Circle().fill(Color.white).frame(width: 3.2).offset(x: -3.2, y: 4.8)
        }
        .frame(width: 20, height: 24)
        .scaleEffect(y: blink ? 0.1 : 1)
    }
}

/// A dot in a workspace. Filled dots are given; empty slots are tapped by the kid.
struct DotView: View {
    enum Kind { case filled, empty, tapped, blue, away }
    var kind: Kind
    var size: CGFloat = 40
    var body: some View {
        switch kind {
        case .filled:
            Circle().fill(Theme.orange).frame(width: size, height: size)
                .shadow(color: Color(red: 0.79, green: 0.48, blue: 0.18), radius: 0, x: 0, y: 3)
        case .tapped:
            Circle().fill(Color(red: 0.62, green: 0.85, blue: 0.54)).frame(width: size, height: size)
                .shadow(color: Color(red: 0.35, green: 0.63, blue: 0.29), radius: 0, x: 0, y: 3)
        case .blue:
            Circle().fill(Color(red: 0.55, green: 0.78, blue: 0.93)).frame(width: size, height: size)
                .shadow(color: Color(red: 0.31, green: 0.55, blue: 0.72), radius: 0, x: 0, y: 3)
        case .away:
            Circle().strokeBorder(Theme.orange.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [2, 4])).frame(width: size, height: size)
        case .empty:
            Circle().strokeBorder(Theme.tileEdge, style: StrokeStyle(lineWidth: 3, dash: [5, 4])).frame(width: size, height: size)
        }
    }
}
