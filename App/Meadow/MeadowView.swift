import SwiftUI
import MeadowEngine

/// The skill graph as a meadow of flowers. A flower is a skill, a path of stepping stones is a dependency.
/// State is shown by growth, never by locks or grey-out. A skill not yet checked is its own dotted seed
/// and never looks passed. The meadow is not a menu: tapping a flower only says its name.
struct MeadowScene: View {
    let graph: SkillGraph
    let profile: ChildProfile
    /// Skills that grew a stage since the meadow was last shown: they pop once as it appears.
    var grew: Set<String> = []
    /// Room kept clear at the top and bottom for the controls that sit over the scene on the home screen.
    var topInset: CGFloat = 86
    var bottomInset: CGFloat = 120

    /// Depth of a skill: the longest chain of prerequisites below it. Earliest skills sit at the bottom.
    private func depths() -> [String: Int] {
        var memo: [String: Int] = [:]
        var visiting = Set<String>()   // a cycle guard: validated content has none, but a bad edge must not crash
        func depth(_ id: String) -> Int {
            if let d = memo[id] { return d }
            if !visiting.insert(id).inserted { return 0 }
            let pre = graph.skill(id)?.prerequisites ?? []
            let d = pre.isEmpty ? 0 : (pre.map(depth).max() ?? 0) + 1
            visiting.remove(id)
            memo[id] = d
            return d
        }
        for s in graph.skills { _ = depth(s.id) }
        return memo
    }

    /// Every skill in the graph gets a place: layers by depth, alternating sides within a layer.
    /// Scene height grows with the number of layers, and the scene scrolls, so a longer track never overlaps.
    private func sceneHeight(viewport: CGFloat) -> CGFloat {
        let layers = (depths().values.max() ?? 0) + 1
        return max(viewport, CGFloat(layers) * 150 + 130)
    }

    /// How many skills share this skill's row decides how wide its name pill may be.
    private func labelWidth(for id: String, width: CGFloat) -> CGFloat {
        let d = depths()
        let inRow = graph.skills.filter { d[$0.id] == d[id] }.count
        return min(150, max(96, width / CGFloat(max(inRow, 1)) - 22))
    }

    private func positions(height: CGFloat) -> [String: CGPoint] {
        let d = depths()
        let layers = (d.values.max() ?? 0) + 1
        _ = layers
        var seen: [Int: Int] = [:]
        var result: [String: CGPoint] = [:]
        for skill in graph.skills {
            let level = d[skill.id] ?? 0
            let k = seen[level, default: 0]; seen[level] = k + 1
            let inLayer = graph.skills.filter { d[$0.id] == level }.count
            let x: CGFloat = inLayer == 1 ? (level % 2 == 0 ? 0.5 : (level % 4 == 1 ? 0.30 : 0.66)) : (inLayer == 2 ? (k == 0 ? 0.27 : 0.73) : 0.2 + 0.6 * CGFloat(k) / CGFloat(inLayer - 1))   // rows of two or three spread across the width so their labels never overlap
            result[skill.id] = CGPoint(x: x, y: (height - 110 - CGFloat(level) * 150) / height)
        }
        return result
    }

    private func petal(for id: String) -> Color {
        Theme.petal(for: id, in: graph)
    }

    var body: some View {
        ZStack(alignment: .top) {
            MeadowSky(topInset: topInset, bottomInset: bottomInset)
            GeometryReader { geo in
                let height = sceneHeight(viewport: geo.size.height - topInset - bottomInset)
                let size = CGSize(width: geo.size.width, height: height)
                let positions = self.positions(height: height)
                let today = graph.todaySkill(for: profile, now: AppClock.now)?.id
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        ZStack {
                            paths(in: size, positions: positions)
                            ForEach(graph.skills) { skill in
                                if let p = positions[skill.id] {
                                    FlowerNode(skill: skill, state: graph.state(of: skill.id, in: profile), petal: petal(for: skill.id), isToday: today == skill.id, grew: grew.contains(skill.id),
                                               labelWidth: labelWidth(for: skill.id, width: size.width))
                                        .position(x: size.width * p.x, y: size.height * p.y)
                                }
                            }
                            Text("More to grow").roundedFont(13, .semibold).foregroundColor(Theme.muted)
                                .padding(.horizontal, 12).padding(.vertical, 4).clayPill(fill: .white)
                                .position(x: size.width * 0.5, y: 18)
                                .accessibilityHidden(true)
                        }
                        .frame(width: size.width, height: size.height)
                        // A 1 pt anchor at today's flower: a positioned view fills the whole scene, so it cannot be scrolled to.
                        .background(alignment: .top) {
                            VStack(spacing: 0) {
                                Color.clear.frame(height: max(0, size.height * (today.flatMap { positions[$0]?.y } ?? 0.5)))
                                Color.clear.frame(height: 1).id("today-anchor")
                                Spacer(minLength: 0)
                            }
                        }
                        .padding(.top, topInset).padding(.bottom, bottomInset)
                        .overlay(alignment: .top) { Color.clear.frame(height: 1).id("scene-top") }
                        .overlay(alignment: .bottom) { Color.clear.frame(height: 1).id("scene-bottom") }
                    }
                    // Open on today's flower, so the track can be long and the kid still lands in the right place.
                    .onAppear { scrollToStart(proxy, today: today, viewport: geo.size.height) }
                    // The card under the meadow can change height (large text, a wrapped chip): centre today's flower in what is still visible.
                    .onChange(of: bottomInset) { _ in scrollToStart(proxy, today: today, viewport: geo.size.height) }
                }
            }
        }
    }

    private func scrollToStart(_ proxy: ScrollViewProxy, today: String?, viewport: CGFloat) {
        let edge = LaunchOptions.current.meadowScroll
        if edge == "top" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { proxy.scrollTo("scene-top", anchor: .top) } }
        else if edge == "bottom" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { proxy.scrollTo("scene-bottom", anchor: .bottom) } }
        else if today != nil {
            // The visible band runs from under the controls to the top of the card, so its middle is not the screen's middle.
            let y = viewport > 0 ? (topInset + viewport - bottomInset) / 2 / viewport : 0.5
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { proxy.scrollTo("today-anchor", anchor: UnitPoint(x: 0.5, y: min(max(y, 0.2), 0.8))) }
        }
    }

    /// Stepping stones between a skill and each of its prerequisites. Forks and joins follow the skill graph.
    private func paths(in size: CGSize, positions: [String: CGPoint]) -> some View {
        ForEach(graph.skills) { skill in
            ForEach(skill.prerequisites, id: \.self) { pre in
                if let a = positions[pre], let b = positions[skill.id] {
                    let done = graph.state(of: pre, in: profile).countsAsPassed
                    StepStones(from: CGPoint(x: size.width * a.x, y: size.height * a.y - 12),
                               to: CGPoint(x: size.width * b.x, y: size.height * b.y - 12), done: done)
                }
            }
        }
    }
}

/// The sky behind the scroll: a gradient, a sun, two soft clouds that drift and the same layered hills the kid screens use.
/// It is laid out inside the safe area against the home controls: the sun sits below the top controls and the hill crests
/// rise above the day card.
struct MeadowSky: View {
    var topInset: CGFloat
    var bottomInset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifted = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.sky, Theme.skyLow, Theme.skyLow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 0) { Spacer(minLength: 0); Theme.hillNear.frame(height: 60) }.ignoresSafeArea()   // under the home indicator
            GeometryReader { geo in
                let drift = drifted && !reduceMotion
                ZStack(alignment: .topLeading) {
                    Circle().fill(RadialGradient(colors: [Theme.sunGlow.opacity(0.9), Theme.sunGlow.opacity(0)], center: .center, startRadius: 10, endRadius: 65))
                        .frame(width: 130, height: 130).position(x: geo.size.width - 48, y: topInset + 34)
                    Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.93, blue: 0.62), Theme.butter, Color(red: 0.96, green: 0.76, blue: 0.28)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: 28)).shadow(color: Theme.honeyEdge.opacity(0.4), radius: 6, y: 4).frame(width: 40, height: 40).position(x: geo.size.width - 48, y: topInset + 34)
                    SoftCloud().frame(width: 110, height: 44)
                        .offset(x: drift ? geo.size.width * 0.55 : geo.size.width * 0.05, y: topInset + 60)
                    SoftCloud().frame(width: 80, height: 32).opacity(0.8)
                        .offset(x: drift ? geo.size.width * 0.15 : geo.size.width * 0.5, y: topInset + 140)
                    // The hills' foot is 80 pt below the top of the area reserved for the panel, so their crests rise above it;
                    // a band of the nearest hill's colour fills the rest.
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Hills().frame(height: 220)
                        Theme.hillNear.frame(height: max(0, bottomInset - 80))
                    }
                    GrassTufts(size: geo.size, bottomInset: bottomInset)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 48).repeatForever(autoreverses: true), value: drifted)
            }
        }
        .onAppear { if !reduceMotion { drifted = true } }
        .accessibilityHidden(true)
    }
}

struct SoftCloud: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Capsule().frame(width: w, height: h * 0.55).position(x: w / 2, y: h * 0.72)
                Circle().frame(width: h * 0.85, height: h * 0.85).position(x: w * 0.32, y: h * 0.45)
                Circle().frame(width: h * 1.1, height: h * 1.1).position(x: w * 0.56, y: h * 0.38)
            }
            .foregroundColor(.white.opacity(0.9))
            .shadow(color: Color(red: 0.45, green: 0.55, blue: 0.7).opacity(0.25), radius: 4, y: 5)
        }
    }
}

/// Small tufts of grass on the hills. Positions come from the index, so the scene never reshuffles.
struct GrassTufts: View {
    var size: CGSize
    var bottomInset: CGFloat
    var body: some View {
        ForEach(0..<14, id: \.self) { i in
            let r1 = CGFloat((i * 7919 + 13) % 100) / 100, r2 = CGFloat((i * 104729 + 7) % 100) / 100
            GrassTuft().frame(width: 22, height: 14)
                .position(x: 16 + (size.width - 32) * r1, y: size.height - bottomInset - 8 - 60 * r2)
        }
        .accessibilityHidden(true)
    }
}

struct GrassTuft: View {
    var body: some View {
        Path { p in
            for (x, lean, hgt) in [(0.25, -0.18, 0.7), (0.5, 0.0, 1.0), (0.75, 0.2, 0.75)] {
                p.move(to: CGPoint(x: x * 22 - 2, y: 14))
                p.addQuadCurve(to: CGPoint(x: x * 22 + lean * 22, y: 14 - 14 * hgt), control: CGPoint(x: x * 22, y: 14 - 8 * hgt))
                p.addLine(to: CGPoint(x: x * 22 + 2, y: 14))
            }
        }
        .fill(Theme.hillNear.opacity(0.75))
    }
}

/// Stepping stones along a bowed path: each a soft stone with a lit top and a small shadow. Passed paths are warmer.
struct StepStones: View {
    var from: CGPoint
    var to: CGPoint
    var done: Bool
    var body: some View {
        let mid = CGPoint(x: (from.x + to.x) / 2 + (to.x > from.x ? -28 : 28), y: (from.y + to.y) / 2)
        ForEach(1..<7, id: \.self) { i in
            let t = CGFloat(i) / 7
            let x = (1 - t) * (1 - t) * from.x + 2 * (1 - t) * t * mid.x + t * t * to.x
            let y = (1 - t) * (1 - t) * from.y + 2 * (1 - t) * t * mid.y + t * t * to.y
            let wide: CGFloat = 22 + CGFloat(i % 3) * 3
            ZStack {
                Ellipse().fill(Theme.stoneEdge.opacity(0.55)).frame(width: wide, height: 14).offset(y: 3)
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.7), done ? Theme.stoneDone : Theme.stone], startPoint: .top, endPoint: .bottom))
                    .frame(width: wide, height: 14)
                    .overlay(Ellipse().strokeBorder(LinearGradient(colors: [.white.opacity(0.9), .clear], startPoint: .top, endPoint: .center), lineWidth: 2))
                    .shadow(color: Theme.stoneEdge.opacity(0.5), radius: 2, y: 2)
            }
            .rotationEffect(.degrees(Double((i * 37) % 17) - 8))
            .position(x: x, y: y)
        }
        .accessibilityHidden(true)
    }
}

struct FlowerNode: View {
    let skill: Skill
    let state: SkillState
    let petal: Color
    let isToday: Bool
    /// True when this skill grew a stage in the session or placement that just finished.
    var grew = false
    /// Widest the name pill may be: narrower when three skills share a row, so labels never collide.
    var labelWidth: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pop: CGFloat = 1

    /// Stable per skill, so neighbours do not sway in step.
    private var phase: Double { Double(skill.id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 97 }) / 97 }

    var body: some View {
        VStack(spacing: 4) {
            if isToday { Text("today").roundedFont(13, .heavy).foregroundColor(.white).padding(.horizontal, 12).padding(.vertical, 3).claySurface(Capsule(), fill: Theme.green, shade: Theme.greenEdge, lift: 0.3, rim: 1.5) }
            FlowerArt(state: state, petal: petal, phase: phase).frame(width: 74, height: 96)
                .scaleEffect(pop, anchor: .bottom)
            // Only today's flower wears its name; the others stay clean and say theirs on a tap.
            if isToday {
                // Three lines: in the narrowest pill (three flowers in a row on an iPhone SE at the largest text size),
                // "Hundreds, tens and ones" needs all three, and two cut it to "tens and o…" even at the smallest scale.
                Text(skill.kidName).roundedFont(14, .heavy).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85).frame(maxWidth: labelWidth)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .claySurface(RoundedRectangle(cornerRadius: Theme.sceneRadius, style: .continuous), fill: Theme.paper, shade: Theme.stoneEdge, lift: 0.4, rim: 2)
            }
        }
        // A flower that grew while the kid was away pops once when the meadow comes back; with Reduce Motion it just shows.
        // Switching kids passes no growth, so it pops nothing.
        .onAppear {
            guard grew, !reduceMotion else { return }
            pop = 0.88
            withAnimation(.spring(response: 0.45, dampingFraction: 0.45).delay(0.25)) { pop = 1 }
        }
        .onTapGesture { Speaker.shared.say(skill.kidName) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(skill.kidName)
        .accessibilityValue(state.rawValue)
        .accessibilityHint("Says the name aloud")
        .accessibilityIdentifier("flower-\(skill.id)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Speaker.shared.say(skill.kidName) }
        #if DEBUG
        .overlay(alignment: .topLeading) { if grew { Color.clear.frame(width: 1, height: 1).accessibilityIdentifier("popped-\(skill.id)") } }   // lets UI tests see which flowers pop
        #endif
    }
}

/// A pointed leaf, widest in the middle.
struct LeafShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.midY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.25))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.midY), control: CGPoint(x: r.midX, y: r.maxY + r.height * 0.25))
        return p
    }
}

/// One flower per state: seed, sprout, bud, bloom. Growth, never a lock or a grey-out.
/// A skill not checked yet keeps its own dotted seed and never looks passed.
struct FlowerArt: View {
    let state: SkillState
    let petal: Color
    var phase: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swayed = false

    private var grown: Bool {
        switch state { case .locked, .notChecked: return false; default: return true }
    }
    private var swaying: Bool { grown && !reduceMotion }

    var body: some View {
        ZStack(alignment: .bottom) {
            switch state {
            case .mastered: bloom(radius: 15); bee
            case .passedAlone: bloom(radius: 13)
            case .inReview: bloom(radius: 13); drop
            case .current: glow; bud; GuideView(size: 30, animated: false).offset(x: 34, y: -70)
            case .inferred: sprout   // likely known, being confirmed: a sprout, so it never looks passed
            case .locked: seed
            case .notChecked: dottedSeed
            }
        }
        // Drawn once to an image so the endless sway only turns that image: animating the live petals cost about 5x the app's CPU while scrolling.
        // Padded so the bee and drop above the flower and the soil rim below it, which sit outside its layout bounds, are not cut off.
        .padding(EdgeInsets(top: 110, leading: 50, bottom: 8, trailing: 50))
        .drawingGroup()
        .padding(EdgeInsets(top: -110, leading: -50, bottom: -8, trailing: -50))
        .rotationEffect(.degrees(swaying ? (swayed ? 1.5 : -1.5) : 0), anchor: .bottom)
        .animation(swaying ? .easeInOut(duration: 2.6 + phase * 1.6).repeatForever(autoreverses: true) : nil, value: swayed)
        .onAppear { if swaying { swayed = true } }
        // A flower that grows while shown starts swaying then, and Reduce Motion stops it at once.
        .onChange(of: swaying) { now in swayed = now }
    }

    private func leaf(tilt: Double, dx: CGFloat, dy: CGFloat, size: CGFloat = 1) -> some View {
        LeafShape().fill(LinearGradient(colors: [Theme.leaf, Theme.leafDark], startPoint: .top, endPoint: .bottom))
            .frame(width: 22 * size, height: 10 * size).rotationEffect(.degrees(tilt)).offset(x: dx, y: dy)
    }

    private func stem(height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(LinearGradient(colors: [Theme.leaf, Theme.leafDark], startPoint: .top, endPoint: .bottom)).frame(width: 5, height: height)
            leaf(tilt: -28, dx: -13, dy: -height * 0.3)
            leaf(tilt: 28, dx: 14, dy: -height * 0.48)
        }
    }

    /// Two rings of petals around a butter centre.
    private func bloom(radius r: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            stem(height: 46)
            ZStack {
                ForEach(0..<8) { i in
                    ZStack { Ellipse().fill(petal).frame(width: r * 0.95, height: r * 1.45).offset(y: -r * 0.95) }
                        .rotationEffect(.degrees(Double(i) * 45))
                }
                ForEach(0..<8) { i in
                    ZStack { Ellipse().fill(petal.opacity(0.7)).overlay(Ellipse().fill(Color.white.opacity(0.35))).frame(width: r * 0.7, height: r * 1.0).offset(y: -r * 0.62) }
                        .rotationEffect(.degrees(Double(i) * 45 + 22.5))
                }
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.92, blue: 0.6), Theme.butter], center: .topLeading, startRadius: 1, endRadius: r))
                    .frame(width: r * 1.1, height: r * 1.1)
                Circle().fill(Theme.honeyEdge.opacity(0.7)).frame(width: r * 0.22, height: r * 0.22).offset(x: -r * 0.18, y: r * 0.1)
                Circle().fill(Theme.honeyEdge.opacity(0.7)).frame(width: r * 0.22, height: r * 0.22).offset(x: r * 0.2, y: -r * 0.12)
            }
            .shadow(color: Theme.sceneShadow, radius: 2, y: 1)
            .offset(y: -44)
        }
    }

    private var bee: some View { GuideView(size: 26, animated: false).offset(x: 24, y: -86) }

    private var drop: some View {
        Image(systemName: "drop.fill").foregroundColor(Color(red: 0.56, green: 0.82, blue: 0.93)).font(.system(size: 20)).offset(x: 26, y: -84)
    }

    private var glow: some View {
        Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.69), Color(red: 1, green: 0.95, blue: 0.69).opacity(0)], center: .center, startRadius: 2, endRadius: 40))
            .frame(width: 84, height: 84).offset(y: -34)
    }

    /// A closed bud: a green teardrop with the petal colour showing at its tip.
    private var bud: some View {
        ZStack(alignment: .bottom) {
            stem(height: 46)
            ZStack(alignment: .top) {
                Ellipse().fill(LinearGradient(colors: [Color(red: 0.62, green: 0.86, blue: 0.58), Theme.leaf], startPoint: .top, endPoint: .bottom))
                    .frame(width: 24, height: 36)
                Ellipse().fill(petal).frame(width: 14, height: 18).offset(y: -2)
                Ellipse().fill(Color.white.opacity(0.4)).frame(width: 5, height: 9).offset(x: -4, y: 3)
            }
            .offset(y: -42)
        }
    }

    /// Two small leaves on a short stem.
    private var sprout: some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(Theme.leafDark).frame(width: 4, height: 26)
            leaf(tilt: -35, dx: -10, dy: -24, size: 1.25)
            leaf(tilt: 35, dx: 11, dy: -26, size: 1.25)
            Ellipse().fill(Theme.soil).frame(width: 34, height: 12).offset(y: 5)
        }
        .offset(y: -4)
    }

    /// A seed under a low mound of soil.
    private var seed: some View {
        ZStack(alignment: .bottom) {
            Ellipse().fill(Theme.soilDark).frame(width: 62, height: 22).offset(y: 6)
            Ellipse().fill(LinearGradient(colors: [Theme.soil, Theme.soilDark], startPoint: .top, endPoint: .bottom)).frame(width: 60, height: 22)
            Ellipse().fill(Color.white.opacity(0.25)).frame(width: 26, height: 6).offset(x: -8, y: -12)
            Capsule().fill(Color(red: 0.61, green: 0.76, blue: 0.54)).frame(width: 7, height: 14).offset(y: -12)
        }.offset(y: -4)
    }

    private var dottedSeed: some View {
        Circle().strokeBorder(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 3, dash: [3, 5]))
            .frame(width: 40, height: 40).offset(y: -10)
    }
}
