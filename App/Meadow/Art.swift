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
            .overlay(HillShape(offset: offset).stroke(Color.white.opacity(0.5), lineWidth: 2).mask(
                LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)))
            .frame(height: height)
    }
}

/// The guide: a round bee made of circles. It speaks the tutor lines.
struct GuideView: View {
    var size: CGFloat = 52
    var body: some View {
        ZStack {
            Ellipse().fill(Color.white).frame(width: size * 0.4, height: size * 0.28).rotationEffect(.degrees(-28)).offset(x: -size * 0.2, y: -size * 0.3)
            Ellipse().fill(Color.white).frame(width: size * 0.4, height: size * 0.28).rotationEffect(.degrees(28)).offset(x: size * 0.2, y: -size * 0.3)
            Ellipse().fill(Theme.butter).frame(width: size * 0.82, height: size * 0.7)
            HStack(spacing: size * 0.44) {
                Capsule().fill(Theme.ink.opacity(0.85)).frame(width: size * 0.07, height: size * 0.34)
                Capsule().fill(Theme.ink.opacity(0.85)).frame(width: size * 0.07, height: size * 0.34)
            }.offset(y: size * 0.08)
            HStack(spacing: size * 0.22) {
                Circle().fill(Theme.ink).frame(width: size * 0.1)
                Circle().fill(Theme.ink).frame(width: size * 0.1)
            }.offset(y: -size * 0.02)
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0))
                p.addQuadCurve(to: CGPoint(x: size * 0.18, y: 0), control: CGPoint(x: size * 0.09, y: size * 0.09))
            }.stroke(Theme.ink, style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: size * 0.18, height: size * 0.09).offset(y: size * 0.14)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your guide, a bee")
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
