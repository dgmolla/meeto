import SwiftUI
import MeadowEngine

/// Visual tokens from the HTML mockups (the reference, not shared code).
enum Theme {
    static let cream = Color(red: 0.984, green: 0.957, blue: 0.886)
    static let paper = Color(red: 1.0, green: 0.980, blue: 0.941)
    static let ink = Color(red: 0.169, green: 0.165, blue: 0.122)
    static let muted = Color(red: 0.365, green: 0.337, blue: 0.259)
    static let green = Color(red: 0.165, green: 0.490, blue: 0.247)
    static let greenEdge = Color(red: 0.106, green: 0.353, blue: 0.169)
    static let greenSoft = Color(red: 0.839, green: 0.937, blue: 0.761)
    static let butter = Color(red: 0.969, green: 0.812, blue: 0.353)
    static let sky = Color(red: 0.749, green: 0.894, blue: 0.961)
    static let honey = Color(red: 1.0, green: 0.941, blue: 0.761)
    static let honeyEdge = Color(red: 0.878, green: 0.675, blue: 0.227)
    static let tileEdge = Color(red: 0.847, green: 0.788, blue: 0.604)
    static let orange = Color(red: 0.949, green: 0.651, blue: 0.353)
}

/// The meadow scene's one palette (cream, butter and green identity), shared by the meadow and the hills on the
/// kid screens, so every scene reads as one place.
extension Theme {
    static let skyTop = Color(red: 0.87, green: 0.90, blue: 0.95)
    static let skyLow = Color(red: 0.90, green: 0.95, blue: 0.86)
    static let hillFar = Color(red: 0.75, green: 0.89, blue: 0.64)
    static let hillMid = Color(red: 0.62, green: 0.82, blue: 0.50)
    static let hillNear = Color(red: 0.50, green: 0.77, blue: 0.42)
    static let hillLight = Color(red: 0.88, green: 0.96, blue: 0.74)
    static let leaf = Color(red: 0.43, green: 0.73, blue: 0.39)
    static let leafDark = Color(red: 0.25, green: 0.60, blue: 0.32)
    static let stoneEdge = Color(red: 0.80, green: 0.73, blue: 0.49)
    static let sand = Color(red: 0.94, green: 0.85, blue: 0.64)
    static let sandWalked = Color(red: 0.98, green: 0.84, blue: 0.52)
    static let sandEdge = Color(red: 0.82, green: 0.71, blue: 0.47)
    static let soil = Color(red: 0.82, green: 0.64, blue: 0.44)
    static let soilDark = Color(red: 0.66, green: 0.48, blue: 0.30)
    /// Petal colours, soft and warm; none of them is red-for-wrong or a lock grey.
    static let petals: [Color] = [Color(red: 0.95, green: 0.55, blue: 0.51), Color(red: 0.78, green: 0.71, blue: 0.94),
                                  Color(red: 0.97, green: 0.81, blue: 0.35), Color(red: 0.62, green: 0.83, blue: 0.93)]
    static let sunGlow = Color(red: 1, green: 0.96, blue: 0.75)
    /// One corner radius for the pills and cards over the scene, and the plain shadow of the placement seed bar, the avatar of a grown-up page and the open blooms on the meadow.
    static let sceneRadius: CGFloat = 14
    static let sceneShadow = Color.black.opacity(0.10)
}

/// Rounded system type that scales with Dynamic Type (typography.md > Supporting Dynamic Type).
/// The point sizes are the design sizes at the default text size; `@ScaledMetric` grows them with the setting.
struct RoundedFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    init(_ size: CGFloat, _ weight: Font.Weight) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
    }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: weight, design: .rounded)) }
}

extension View {
    func roundedFont(_ size: CGFloat, _ weight: Font.Weight = .bold) -> some View { modifier(RoundedFont(size, weight)) }
}

/// Keeps content to a readable width on iPad and in a wide window (layout.md > Adaptability).
struct ReadableWidth: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: 620).frame(maxWidth: .infinity) }
}
extension View { func readableWidth() -> some View { modifier(ReadableWidth()) } }

/// A pressable button in soft clay: a lit top edge, a shaded underside and a soft shadow that shrinks as it is pressed.
/// `edge` is the shade colour under the button, so the honey tile gets a honey shade and the green button a green one.
struct PressableStyle: ButtonStyle {
    var fill: Color = Theme.green
    var edge: Color = Theme.greenEdge
    var foreground: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(configuration: configuration, fill: fill, edge: edge, foreground: foreground)
    }

    /// The button closes under a finger on a quick spring. With Reduce Motion it does not travel: it dims instead.
    struct PressedLabel: View {
        let configuration: Configuration
        let fill: Color, edge: Color, foreground: Color
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .foregroundColor(foreground)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 64)
                .claySurface(RoundedRectangle(cornerRadius: 32, style: .continuous), fill: fill, shade: edge, lift: pressed && !reduceMotion ? 0.2 : 1)
                .offset(y: pressed && !reduceMotion ? 4 : 0)
                .opacity(pressed && reduceMotion ? 0.7 : 1)
                .animation(reduceMotion ? Motion.fade : Motion.press, value: pressed)
        }
    }
}

/// The soft clay look: a puffy shape, lighter on top, with a bright rim on its upper edge, a shaded underside and a soft shadow.
/// It draws only behind the content, so it never changes a frame or a tap target. `lift` scales the shadow (1 resting, small pressed).
struct ClaySurface<S: InsettableShape>: ViewModifier {
    var shape: S
    var fill: Color
    var shade: Color
    var lift: CGFloat = 1
    var rim: CGFloat = 3
    func body(content: Content) -> some View {
        content.background(
            ZStack {
                shape.fill(fill).shadow(color: shade.opacity(0.5), radius: 10 * lift, x: 0, y: 8 * lift)
                shape.fill(LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center))
                shape.fill(LinearGradient(colors: [.clear, shade.opacity(0.1)], startPoint: UnitPoint(x: 0.5, y: 0.6), endPoint: .bottom))
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4)), lineWidth: rim)
            })
    }
}
extension View {
    func claySurface<S: InsettableShape>(_ shape: S, fill: Color, shade: Color, lift: CGFloat = 1, rim: CGFloat = 3) -> some View {
        modifier(ClaySurface(shape: shape, fill: fill, shade: shade, lift: lift, rim: rim))
    }
    /// A small clay pill for the labels and chips that sit over the scene.
    func clayPill(fill: Color = Theme.paper, shade: Color = Theme.stoneEdge) -> some View {
        claySurface(Capsule(), fill: fill, shade: shade, lift: 0.3, rim: 2)
    }
}

/// The clear-meadow look: the meadow frames a screen and plain paper holds what a kid reads or taps.
extension Theme {
    static let cardRadius: CGFloat = 30
    static let cardShadow = Color(red: 0.24, green: 0.16, blue: 0).opacity(0.16)
    /// Soft pastels for a kid's initial, kept apart from the honey of a wrong answer and from any red.
    static let avatars: [Color] = [Color(red: 0.98, green: 0.78, blue: 0.76), Color(red: 0.85, green: 0.80, blue: 0.96),
                                   Color(red: 0.81, green: 0.91, blue: 0.96)]
}

/// A skill's petal colour: the meadow and the day card colour a flower the same way, by its place in the graph.
extension Theme {
    static func petal(for id: String, in graph: SkillGraph) -> Color {
        petals[(graph.skills.firstIndex { $0.id == id } ?? 0) % petals.count]
    }
}

/// A clay card over the meadow: one shape for the day card and the problem card. Inside it, dots and words stay flat.
struct PaperCard: ViewModifier {
    var radius = Theme.cardRadius
    func body(content: Content) -> some View {
        content.claySurface(RoundedRectangle(cornerRadius: radius, style: .continuous), fill: Theme.paper, shade: Theme.soil, lift: 1.2)
    }
}
extension View { func paperCard(radius: CGFloat = Theme.cardRadius) -> some View { modifier(PaperCard(radius: radius)) } }

/// The flat paper card the grown-up pages keep: they stay in the Settings look and take no clay.
extension View {
    func flatPaperCard(radius: CGFloat = Theme.cardRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.paper).shadow(color: Theme.cardShadow, radius: 14, y: 6))
    }
}
