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

/// A leaf-shaped wing: pointed at the root, round at the tip.
private struct WingShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.maxX * 1.15, y: r.maxY * 0.7), control2: CGPoint(x: r.maxX * 1.05, y: r.minY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.minX - r.maxX * 0.05, y: r.minY), control2: CGPoint(x: r.minX - r.maxX * 0.15, y: r.maxY * 0.7))
        p.closeSubpath()
        return p
    }
}

/// The guide: a round, friendly bee. It speaks the tutor lines.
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

    var body: some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.12)).frame(width: size * 0.5, height: size * 0.07).blur(radius: size * 0.02).offset(y: size * 0.46)
            Group {
                wing(angle: -24, dx: -0.2)
                wing(angle: 24, dx: 0.2)
                antennae
                body_
                face
            }
            .offset(y: moving ? (hover ? -size * 0.025 : size * 0.025) : 0)
            .animation(moving ? Motion.loop(Motion.hoverDuration) : nil, value: hover)
        }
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

    /// Two translucent wings pivoting at the top of the body.
    private func wing(angle: Double, dx: CGFloat) -> some View {
        let flap: Double = moving ? (flutter ? 9 : -4) : 0
        let turn: Double = angle + (dx < 0 ? -flap : flap)
        let lit = Color.white.opacity(0.95)
        let shade = Color(red: 0.8, green: 0.92, blue: 0.98).opacity(0.7)
        let edge = max(1, size * 0.012)
        return WingShape()
            .fill(LinearGradient(colors: [lit, shade], startPoint: .top, endPoint: .bottom))
            .overlay(WingShape().stroke(Color.white.opacity(0.9), lineWidth: edge))
            .frame(width: size * 0.3, height: size * 0.42)
            .offset(y: -size * 0.21)
            .rotationEffect(.degrees(turn))
            .animation(moving ? Motion.loop(Motion.wingBeat) : nil, value: flutter)
            .offset(x: size * dx, y: -size * 0.12)
    }

    private var antennae: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 0))
                    p.addQuadCurve(to: CGPoint(x: side * size * 0.13, y: -size * 0.14), control: CGPoint(x: side * size * 0.02, y: -size * 0.1))
                }
                .stroke(Theme.ink.opacity(0.8), style: StrokeStyle(lineWidth: max(1, size * 0.03), lineCap: .round))
                .frame(width: 1, height: 1)
                .overlay(Circle().fill(Theme.ink.opacity(0.85)).frame(width: size * 0.06).offset(x: side * size * 0.13, y: -size * 0.14))
                .offset(x: side * size * 0.12, y: -size * 0.31)
            }
        }
    }

    /// The round body: warm butter, lit from the top, with its two stripes drawn inside it so they can never leave it.
    private var body_: some View {
        ZStack {
            Ellipse().fill(LinearGradient(colors: [Color(red: 1, green: 0.89, blue: 0.5), Theme.butter], startPoint: .top, endPoint: .bottom))
            VStack(spacing: size * 0.07) {
                Capsule().fill(Theme.ink.opacity(0.82)).frame(height: size * 0.09)
                Capsule().fill(Theme.ink.opacity(0.82)).frame(height: size * 0.09)
            }.offset(y: size * 0.2)
            Ellipse().fill(Color.white.opacity(0.55)).frame(width: size * 0.4, height: size * 0.14).blur(radius: size * 0.03).offset(x: -size * 0.1, y: -size * 0.2)
            Ellipse().fill(LinearGradient(colors: [.clear, Color(red: 0.8, green: 0.55, blue: 0.1).opacity(0.3)], startPoint: UnitPoint(x: 0.5, y: 0.6), endPoint: .bottom))
        }
        .frame(width: size * 0.84, height: size * 0.72)
        .clipShape(Ellipse())
        .overlay(Ellipse().stroke(Theme.ink.opacity(0.14), lineWidth: max(1, size * 0.015)))
        .offset(y: size * 0.04)
    }

    private var face: some View {
        ZStack {
            HStack(spacing: size * 0.2) { eye; eye }.offset(y: -size * 0.06)
            HStack(spacing: size * 0.4) {
                Circle().fill(Theme.petals[0].opacity(0.5)).frame(width: size * 0.13)
                Circle().fill(Theme.petals[0].opacity(0.5)).frame(width: size * 0.13)
            }.offset(y: size * 0.05)
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0))
                p.addQuadCurve(to: CGPoint(x: size * 0.18, y: 0), control: CGPoint(x: size * 0.09, y: size * 0.09))
            }
            .stroke(Theme.ink, style: StrokeStyle(lineWidth: max(1, size * 0.035), lineCap: .round))
            .frame(width: size * 0.18, height: size * 0.09).offset(y: size * 0.07)
        }
    }

    private var eye: some View {
        ZStack(alignment: .topTrailing) {
            Ellipse().fill(Theme.ink).frame(width: size * 0.12, height: size * 0.16)
            Circle().fill(Color.white).frame(width: size * 0.05).offset(x: -size * 0.01, y: size * 0.02)
        }
        .frame(width: size * 0.12, height: size * 0.16)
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
