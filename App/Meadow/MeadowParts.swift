import SwiftUI

/// Progress as a row of buds that ends in a flower: no count and no timer, just how far along today is.
/// `done` buds are lit, the next one is ringed, the rest are plain. VoiceOver reads the label once and the count as its value.
struct BudsBar: View {
    var total: Int
    var done: Int
    /// The bud that has just filled; it pops once.
    var justFilled: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                Capsule()
                    .fill(i < done ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.50, green: 0.81, blue: 0.45), Color(red: 0.25, green: 0.60, blue: 0.33)], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(i == done ? Theme.greenSoft : Theme.tileEdge.opacity(0.35)))
                    .overlay(Capsule().stroke(Theme.leafDark, lineWidth: i == done ? 2.5 : 0))
                    .frame(height: 12)
                    .scaleEffect(popped && i == justFilled ? 1.5 : 1)
                    .animation(Motion.pop, value: popped)
                    // The bud the next right answer fills: the pollen flies to it.
                    .background { if i == done { GeometryReader { g in Color.clear.preference(key: BudFrameKey.self, value: g.frame(in: .named(pollenSpace))) } } }
            }
            MiniBloom(petal: Theme.petals[0]).frame(width: 28, height: 28)
        }
        .padding(.horizontal, 14).frame(minHeight: 44)
        .clayPill(fill: .white)
        .onChange(of: justFilled) { new in
            guard new != nil, !reduceMotion else { return }
            popped = true
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.hopDuration) { popped = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On the way to done")
        .accessibilityValue("\(min(done, total)) of \(total)")
        .accessibilityIdentifier("progressBar")
    }
}

/// The bee as the help control: a honey pill with the guide's face and the word Help, a full 44 pt target.
/// Its frame sits inside the label so the whole pill takes the touch.
struct BeeHelpButton: View {
    /// The session keeps `hintButton`, the identifier the Help control had when it was a question mark.
    var identifier = "helpButton"
    /// A count the owner raises to make the bee hop; the owner raises it after any rebuild, so the bee on screen hops.
    var hops = 0
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hop = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                GuideView(size: 40, animated: false)
                    .offset(y: hop ? -Motion.hopHeight : 0)
                    .animation(Motion.pop, value: hop)
                Text("Help").roundedFont(19, .heavy).foregroundColor(Theme.ink)
            }
            .onChange(of: hops) { _ in
                guard !reduceMotion else { return }
                hop = true
                DispatchQueue.main.asyncAfter(deadline: .now() + Motion.hopDuration) { hop = false }
            }
            .padding(.leading, 6).padding(.trailing, 16)
            .frame(minWidth: 44, minHeight: 56)
            .claySurface(Capsule(), fill: Theme.butter, shade: Theme.honeyEdge, lift: 0.6, rim: 2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Help from the bee").accessibilityIdentifier(identifier)
    }
}

/// A kid's face on the home screen: a pastel circle with the nickname's first letter.
/// The chosen kid has a green ring; nobody is greyed out.
struct KidAvatar: View {
    var nickname: String
    var index: Int
    var chosen: Bool
    /// The grown-up pages keep a flat avatar.
    var flat = false
    var body: some View {
        let fill = Theme.avatars[index % Theme.avatars.count]
        let letter = Text(nickname.prefix(1).uppercased())
            .roundedFont(19, .heavy).foregroundColor(Theme.ink)
            .frame(width: 44, height: 44)
        let ring = Circle().stroke(chosen ? Theme.green : Color.white, lineWidth: chosen ? 3 : 2.5)
        if flat {
            letter.background(Circle().fill(fill)).overlay(ring).shadow(color: Theme.sceneShadow, radius: 3, y: 2)
        } else {
            letter.claySurface(Circle(), fill: fill, shade: Theme.soilDark, lift: 0.3, rim: 2).overlay(ring)
        }
    }
}

/// A small flower for the end of a bud row and the day card: six petals round a butter centre.
struct MiniBloom: View {
    var petal: Color
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                ForEach(0..<6) { i in
                    Ellipse().fill(petal).overlay(Ellipse().fill(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .center))).shadow(color: petal.opacity(0.4), radius: 1, y: 1).frame(width: d * 0.3, height: d * 0.42).offset(y: -d * 0.28).rotationEffect(.degrees(Double(i) * 60))
                }
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.93, blue: 0.62), Theme.butter], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: d * 0.2)).frame(width: d * 0.3, height: d * 0.3)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityHidden(true)
    }
}
