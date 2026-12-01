import SwiftUI

/// Rolling hills along the bottom of kid screens. The problem area itself stays plain.
struct Hills: View {
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                hill(geo, height: 150, offset: 0.0, color: Color(red: 0.75, green: 0.89, blue: 0.64))
                hill(geo, height: 110, offset: 0.4, color: Color(red: 0.62, green: 0.82, blue: 0.50))
                hill(geo, height: 70, offset: 0.8, color: Color(red: 0.50, green: 0.77, blue: 0.42))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func hill(_ geo: GeometryProxy, height: CGFloat, offset: Double, color: Color) -> some View {
        Path { p in
            let w = geo.size.width
            p.move(to: CGPoint(x: 0, y: height))
            p.addCurve(to: CGPoint(x: w, y: height * 0.45),
                       control1: CGPoint(x: w * (0.25 + offset * 0.1), y: -height * 0.1),
                       control2: CGPoint(x: w * (0.65 - offset * 0.1), y: height * 0.9))
            p.addLine(to: CGPoint(x: w, y: height))
            p.closeSubpath()
        }
        .fill(color)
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
