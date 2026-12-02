import SwiftUI
import MeadowEngine

/// The skill graph as a meadow of flowers. A flower is a skill, a path of stepping stones is a dependency.
/// State is shown by growth, never by locks or grey-out. A skill not yet checked is its own dotted seed
/// and never looks passed. The meadow is not a menu: tapping a flower only says its name.
struct MeadowScene: View {
    let graph: SkillGraph
    let profile: ChildProfile
    /// Room kept clear at the top and bottom for the controls that sit over the scene on the home screen.
    var topInset: CGFloat = 86
    var bottomInset: CGFloat = 120

    private let palette: [Color] = [Color(red: 0.95, green: 0.55, blue: 0.51), Color(red: 0.78, green: 0.71, blue: 0.94),
                                     Color(red: 0.97, green: 0.81, blue: 0.35), Color(red: 0.62, green: 0.83, blue: 0.93)]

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
        palette[(graph.skills.firstIndex { $0.id == id } ?? 0) % palette.count]
    }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.87, green: 0.90, blue: 0.95), Theme.sky, Color(red: 0.90, green: 0.95, blue: 0.86), Color(red: 0.75, green: 0.89, blue: 0.64)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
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
                                    FlowerNode(skill: skill, state: graph.state(of: skill.id, in: profile), petal: petal(for: skill.id), isToday: today == skill.id,
                                               labelWidth: labelWidth(for: skill.id, width: size.width))
                                        .position(x: size.width * p.x, y: size.height * p.y)
                                }
                            }
                            Text("More to grow").roundedFont(13, .semibold).foregroundColor(Theme.muted)
                                .padding(.horizontal, 12).padding(.vertical, 4).background(Capsule().fill(Color.white.opacity(0.85)))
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
                    }
                    // Open on today's flower, so the track can be long and the kid still lands in the right place.
                    .onAppear { if let today { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { proxy.scrollTo("today-anchor", anchor: UnitPoint(x: 0.5, y: 0.5)) } } }
                }
            }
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

struct StepStones: View {
    var from: CGPoint
    var to: CGPoint
    var done: Bool
    var body: some View {
        let mid = CGPoint(x: (from.x + to.x) / 2 + (to.x > from.x ? -24 : 24), y: (from.y + to.y) / 2)
        ForEach(1..<7, id: \.self) { i in
            let t = CGFloat(i) / 7
            let x = (1 - t) * (1 - t) * from.x + 2 * (1 - t) * t * mid.x + t * t * to.x
            let y = (1 - t) * (1 - t) * from.y + 2 * (1 - t) * t * mid.y + t * t * to.y
            Ellipse().fill(done ? Color(red: 0.95, green: 0.86, blue: 0.63) : Color(red: 0.91, green: 0.86, blue: 0.72))
                .frame(width: 22, height: 14)
                .shadow(color: Color(red: 0.80, green: 0.73, blue: 0.49), radius: 0, x: 0, y: 3)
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
    /// Widest the name pill may be: narrower when three skills share a row, so labels never collide.
    var labelWidth: CGFloat = 150

    var body: some View {
        VStack(spacing: 4) {
            if isToday { Text("today").roundedFont(13, .heavy).foregroundColor(.white).padding(.horizontal, 12).padding(.vertical, 3).background(Capsule().fill(Theme.green)) }
            FlowerArt(state: state, petal: petal).frame(width: 74, height: 96)
            Text(skill.kidName).roundedFont(14, .heavy).foregroundColor(Theme.ink)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).frame(maxWidth: labelWidth)   // long names wrap instead of colliding
                .padding(.horizontal, 10).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(red: 0.90, green: 0.84, blue: 0.68), lineWidth: 1.5))
        }
        .onTapGesture { Speaker.shared.say(skill.kidName) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(skill.kidName)
        .accessibilityValue(state.rawValue)
        .accessibilityHint("Says the name aloud")
        .accessibilityIdentifier("flower-\(skill.id)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Speaker.shared.say(skill.kidName) }
    }
}

/// One flower per state: growth, never a lock or a grey-out.
struct FlowerArt: View {
    let state: SkillState
    let petal: Color

    var body: some View {
        ZStack(alignment: .bottom) {
            switch state {
            case .mastered: bloom(radius: 14, ring: 16); bee
            case .passedAlone: bloom(radius: 12, ring: 14)
            case .inReview: bloom(radius: 12, ring: 14); drop
            case .current: glow; bud; GuideView(size: 30).offset(x: 34, y: -70)
            case .inferred: bud   // likely known, being confirmed: a bud, not a bloom, so it never looks passed
            case .locked: mound
            case .notChecked: dottedSeed
            }
        }
    }

    private var stem: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.25, green: 0.60, blue: 0.32)).frame(width: 5, height: 46)
            Ellipse().fill(Color(red: 0.43, green: 0.73, blue: 0.39)).frame(width: 22, height: 10).rotationEffect(.degrees(-25)).offset(x: -13, y: -14)
            Ellipse().fill(Color(red: 0.43, green: 0.73, blue: 0.39)).frame(width: 22, height: 10).rotationEffect(.degrees(25)).offset(x: 14, y: -22)
        }
    }

    private func bloom(radius: CGFloat, ring: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            stem
            ZStack {
                ForEach(0..<6) { i in
                    Circle().fill(petal).frame(width: radius * 1.9, height: radius * 1.9)
                        .offset(x: ring * CGFloat(cos(Double(i) * .pi / 3)), y: ring * CGFloat(sin(Double(i) * .pi / 3)))
                }
                Circle().fill(Theme.butter).frame(width: radius * 1.7, height: radius * 1.7)
            }.offset(y: -44)
        }
    }

    private var bee: some View {
        GuideView(size: 26).offset(x: 24, y: -86)
    }

    private var drop: some View {
        Image(systemName: "drop.fill").foregroundColor(Color(red: 0.56, green: 0.82, blue: 0.93)).font(.system(size: 20)).offset(x: 26, y: -84)
    }

    private var glow: some View {
        Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.69), Color(red: 1, green: 0.95, blue: 0.69).opacity(0)], center: .center, startRadius: 2, endRadius: 40))
            .frame(width: 84, height: 84).offset(y: -34)
    }

    private var bud: some View {
        ZStack(alignment: .bottom) {
            stem
            Capsule().fill(Color(red: 0.56, green: 0.82, blue: 0.54)).frame(width: 24, height: 38)
                .overlay(Capsule().stroke(Color(red: 0.31, green: 0.65, blue: 0.38), lineWidth: 2))
                .overlay(alignment: .top) { Capsule().fill(petal).frame(width: 14, height: 14) }
                .offset(y: -42)
        }
    }

    private var mound: some View {
        ZStack(alignment: .bottom) {
            Ellipse().fill(Color(red: 0.72, green: 0.54, blue: 0.35)).frame(width: 60, height: 22).offset(y: 6)
            Ellipse().fill(Color(red: 0.82, green: 0.64, blue: 0.44)).frame(width: 60, height: 22)
            Capsule().fill(Color(red: 0.61, green: 0.76, blue: 0.54)).frame(width: 12, height: 22).offset(y: -12)
        }.offset(y: -4)
    }

    private var dottedSeed: some View {
        Circle().strokeBorder(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 3, dash: [3, 5]))
            .frame(width: 40, height: 40).offset(y: -10)
    }
}
