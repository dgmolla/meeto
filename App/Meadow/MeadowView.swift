import SwiftUI
import MeadowEngine

/// The skill graph as a meadow of flowers: one sand trail climbs through every skill in the order of skills.json, which is
/// the order today's flower is picked in. Every flower stands on the same soil bed and carries its name on a plant marker,
/// whatever it has grown to. State is shown by growth, never by locks or grey-out. A skill not yet checked is its own dotted
/// seed and never looks passed. The meadow is not a menu: tapping a flower only says its name.
struct MeadowScene: View {
    let graph: SkillGraph
    let profile: ChildProfile
    /// Skills that grew a stage since the meadow was last shown: they pop once as it appears.
    var grew: Set<String> = []
    /// Room kept clear at the top and bottom for the controls that sit over the scene on the home screen.
    var topInset: CGFloat = 86
    var bottomInset: CGFloat = 120
    /// 1 at the default text size; the layout measures every name against it, so the largest size still fits.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    private func petal(for id: String) -> Color {
        Theme.petal(for: id, in: graph)
    }

    var body: some View {
        ZStack(alignment: .top) {
            MeadowSky(topInset: topInset, bottomInset: bottomInset)
            GeometryReader { geo in
                let viewport = geo.size.height - topInset - bottomInset
                let layout = MapLayout.make(names: graph.skills.map(\.kidName), width: geo.size.width, textScale: textScale)
                // A tall screen keeps the trail at the bottom of the scene, where the first flower starts.
                let lift = max(0, viewport - layout.size.height)
                let size = CGSize(width: geo.size.width, height: max(viewport, layout.size.height))
                let today = graph.todaySkill(for: profile, now: AppClock.now)?.id
                let todayIndex = today.flatMap { id in graph.skills.firstIndex { $0.id == id } }
                let todayY = todayIndex.map { layout.stops[$0].base.y + lift } ?? size.height / 2
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        ZStack(alignment: .topLeading) {
                            // The trail comes up from the hills at the bottom, passes every flower, and leaves toward "More to grow".
                            // A stretch is the warmer sand when the flower it leaves has been passed (the lead-in always is),
                            // so the warm part ends where the passed flowers end, wherever today's flower is.
                            SandTrail(points: layout.trail(sceneHeight: size.height, lift: lift),
                                      walked: [true] + graph.skills.map { graph.state(of: $0.id, in: profile).countsAsPassed })
                            ForEach(Array(graph.skills.enumerated()), id: \.element.id) { index, skill in
                                let stop = layout.stops[index]
                                let height = stop.label.maxY - stop.art.minY
                                FlowerNode(skill: skill, state: graph.state(of: skill.id, in: profile), petal: petal(for: skill.id), isToday: today == skill.id, grew: grew.contains(skill.id),
                                           labelWidth: layout.labelWidth)
                                    .frame(width: layout.labelWidth, height: height, alignment: .top)
                                    .position(x: stop.base.x, y: stop.art.minY + lift + height / 2)
                            }
                            Text("More to grow").roundedFont(13, .semibold).foregroundColor(Theme.muted)
                                .padding(.horizontal, 12).padding(.vertical, 4).clayPill(fill: .white)
                                .position(layout.signCenter)
                                .accessibilityHidden(true)
                        }
                        .frame(width: size.width, height: size.height)
                        // A 1 pt anchor at today's flower: a positioned view fills the whole scene, so it cannot be scrolled to.
                        .background(alignment: .top) {
                            VStack(spacing: 0) {
                                Color.clear.frame(height: max(0, todayY))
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
                // Every flower has a name, so a name must never garble against the greeting, Grown-ups or the clock:
                // the scene itself fades out across the band under the top controls and the sky stays drawn behind it.
                // The same goes behind the day card: the mask ends at the safe area, 8 pt below the card, so without
                // a fade there a name would show half cut in that strip.
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .clear, location: min(0.5, (topInset + MapLayout.fadeClear) / max(geo.size.height, 1))),
                                           .init(color: .black, location: min(0.6, (topInset + MapLayout.fadeFull) / max(geo.size.height, 1))),
                                           .init(color: .black, location: max(0.7, (geo.size.height - bottomInset + 8) / max(geo.size.height, 1))),
                                           .init(color: .clear, location: max(0.75, (geo.size.height - 8) / max(geo.size.height, 1))),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                )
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
}

/// One sand path, a smooth wave through every flower's soil bed. It is one stroke, so it cannot scatter or cross itself.
struct SandTrail: View {
    var points: [CGPoint]
    /// One flag per point: the stretch that leaves that point is drawn in the warmer sand when it is true.
    var walked: [Bool]
    private func wave(where include: (Int) -> Bool) -> Path {
        var p = Path()
        for (i, (a, b)) in zip(points, points.dropFirst()).enumerated() where include(i) {
            let mid = (a.y + b.y) / 2
            p.move(to: a)
            p.addCurve(to: b, control1: CGPoint(x: a.x, y: mid), control2: CGPoint(x: b.x, y: mid))
        }
        return p
    }
    var body: some View {
        ZStack {
            let all = wave { _ in true }, warm = wave { walked.indices.contains($0) && walked[$0] }
            all.stroke(Theme.sandEdge, style: StrokeStyle(lineWidth: 26, lineCap: .round, lineJoin: .round)).offset(y: 2)
            all.stroke(Theme.sand, style: StrokeStyle(lineWidth: 20, lineCap: .round, lineJoin: .round))
            warm.stroke(Theme.sandWalked, style: StrokeStyle(lineWidth: 20, lineCap: .round, lineJoin: .round))
            all.stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).offset(x: -3, y: -1)
        }
        .accessibilityHidden(true)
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
                .animation(reduceMotion ? nil : Motion.loop(Motion.driftDuration), value: drifted)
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

/// A flower on its soil bed, with its name on a plant marker in front. Every flower names itself in full ink in every
/// state, so a seed is as readable as a bloom; today's marker is green with white text, under the existing tab.
struct FlowerNode: View {
    let skill: Skill
    let state: SkillState
    let petal: Color
    let isToday: Bool
    /// True when this skill grew a stage in the session or placement that just finished.
    var grew = false
    /// Widest the marker may be, from the map layout, which has measured every name against the screen.
    let labelWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pop: CGFloat = 1

    /// Stable per skill, so neighbours do not sway in step.
    private var phase: Double { Double(skill.id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 97 }) / 97 }

    var body: some View {
        VStack(spacing: 0) {
            // The tab's room is always kept, so a flower never moves when it becomes today's.
            ZStack {
                if isToday { Text("today").roundedFont(13, .heavy).foregroundColor(.white).padding(.horizontal, 12).padding(.vertical, 3).claySurface(Capsule(), fill: Theme.green, shade: Theme.greenEdge, lift: 0.3, rim: 1.5) }
            }
            .frame(height: MapLayout.tabHeight, alignment: .bottom)
            ZStack(alignment: .bottom) {
                SoilBed()
                FlowerArt(state: state, petal: petal, phase: phase, onBed: true)
                    .scaleEffect(pop, anchor: .bottom)
            }
            .frame(width: 84, height: MapLayout.artSize.height, alignment: .bottom)
            marker
                .padding(.top, MapLayout.markerDrop)
        }
        // A flower that grew while the kid was away pops once when the meadow comes back; with Reduce Motion it just shows.
        // Switching kids passes no growth, so it pops nothing.
        .onAppear {
            guard grew, !reduceMotion else { return }
            pop = 0.88
            withAnimation(Motion.pop.delay(Motion.popDelay)) { pop = 1 }
        }
        .contentShape(Rectangle())
        .onTapGesture { Speaker.shared.say(skill.kidName) }
        // The marker's name is part of this one element, so VoiceOver says it once.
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

    /// A paper tag on a short stake pushed into the bed. The same ink in every state: a later flower is not dimmed.
    private var marker: some View {
        Text(skill.kidName).roundedFont(MapLayout.nameSize, .heavy).foregroundColor(isToday ? .white : Theme.ink)
            .multilineTextAlignment(.center).lineLimit(MapLayout.nameLines).minimumScaleFactor(0.85)
            .padding(.horizontal, MapLayout.labelPad.width).padding(.vertical, MapLayout.labelPad.height)
            .frame(maxWidth: labelWidth)
            .fixedSize(horizontal: false, vertical: true)
            .claySurface(RoundedRectangle(cornerRadius: Theme.sceneRadius, style: .continuous), fill: isToday ? Theme.green : Theme.paper, shade: isToday ? Theme.greenEdge : Theme.soil, lift: 0.4, rim: 2)
            .background(alignment: .top) {
                Capsule().fill(Theme.soilDark).frame(width: 6, height: 20).offset(y: -12)
            }
    }
}

/// The ground every flower stands on, the same whatever it has grown to.
struct SoilBed: View {
    var body: some View {
        ZStack {
            Ellipse().fill(Theme.soilDark).frame(width: 84, height: 28).offset(y: 2)
            Ellipse().fill(LinearGradient(colors: [Theme.soil, Theme.soilDark], startPoint: .top, endPoint: .bottom)).frame(width: 82, height: 26)
            Ellipse().fill(Color.white.opacity(0.22)).frame(width: 40, height: 6).offset(x: -10, y: -6)
        }
        .frame(width: 84, height: 30)
        .offset(y: 13)
        .accessibilityHidden(true)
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
    /// True on the meadow, where a soil bed already lies under every flower: the sprout then draws no soil and the seed a small mound only.
    var onBed = false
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
        .animation(swaying ? Motion.loop(Motion.swayBase + phase * Motion.swayRange) : nil, value: swayed)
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
            if !onBed { Ellipse().fill(Theme.soil).frame(width: 34, height: 12).offset(y: 5) }
        }
        .offset(y: -4)
    }

    /// A seed under a low mound of soil.
    private var seed: some View {
        ZStack(alignment: .bottom) {
            // On the bed the seed's mound is a small hump, so the bed reads as the ground and the mound as the seed.
            let wide: CGFloat = onBed ? 34 : 60, deep: CGFloat = onBed ? 14 : 22
            Ellipse().fill(Theme.soilDark).frame(width: wide + 2, height: deep).offset(y: onBed ? 2 : 6)
            Ellipse().fill(LinearGradient(colors: [Theme.soil, Theme.soilDark], startPoint: .top, endPoint: .bottom)).frame(width: wide, height: deep)
            Ellipse().fill(Color.white.opacity(0.25)).frame(width: wide * 0.43, height: 6).offset(x: -wide * 0.13, y: -deep * 0.55)
            Capsule().fill(Color(red: 0.61, green: 0.76, blue: 0.54)).frame(width: 7, height: 14).offset(y: -deep * 0.55)
        }.offset(y: -4)
    }

    private var dottedSeed: some View {
        Circle().strokeBorder(Color(red: 0.43, green: 0.37, blue: 0.24), style: StrokeStyle(lineWidth: 3, dash: [3, 5]))
            .frame(width: 40, height: 40).offset(y: -10)
    }
}
