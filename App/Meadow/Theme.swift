import SwiftUI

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

/// A pressable button: a solid darker bottom edge that closes when pressed.
struct PressableStyle: ButtonStyle {
    var fill: Color = Theme.green
    var edge: Color = Theme.greenEdge
    var foreground: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(foreground)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous).fill(fill)
                    .shadow(color: edge, radius: 0, x: 0, y: configuration.isPressed ? 1 : 6))
            .offset(y: configuration.isPressed ? 5 : 0)
    }
}

struct Card<Content: View>: View {
    var content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.paper))
            .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
    }
}
