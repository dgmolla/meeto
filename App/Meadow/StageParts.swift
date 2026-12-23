import SwiftUI
import MeadowEngine

/// A round speaker that sits beside the line it reads: a full 44 pt target, spoken on tap. With an `arrivalKey` its screen reads the line aloud when it opens.
struct SpeakerDot: View {
    var text: String
    var arrivalKey: String? = nil
    @State private var ringing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Button { Speaker.shared.say(text) } label: {
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 18, weight: .bold))
                .foregroundColor(Color(red: 0.11, green: 0.37, blue: 0.5))
                .frame(width: 44, height: 44).background(Circle().fill(Theme.sky))
                .overlay(Circle().stroke(Color(red: 0.11, green: 0.37, blue: 0.5).opacity(0.55), lineWidth: 3).opacity(ringing ? 1 : 0)
                    .animation(reduceMotion ? nil : Motion.fade, value: ringing))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Plays aloud").accessibilityIdentifier("speakButton")
        .modifier(ReadsOnArrival(text: text, key: arrivalKey))
        .onReceive(NotificationCenter.default.publisher(for: Speaker.stateDidChange)) { _ in
            ringing = Speaker.shared.isSpeaking && Speaker.shared.readsOnItsOwn
        }
    }
}

/// A calm full-screen moment: the meadow sky with a picture in it, and one paper card at the thumb with a title, a spoken line
/// and the one button. First run and placement use it for every screen that is not a form or a question.
struct StageScreen<Art: View, Foot: View>: View {
    var title: String
    var titleID: String
    var titleSize: CGFloat = 30
    var line: String
    var lineID: String
    /// Shows the speaker beside the line; it reads the title and then the line.
    var speaks = true
    /// What the speaker says when that is not the title and then the line (the hand-off speaks only its greeting, which has a recorded clip for every nickname).
    var spoken: String? = nil
    /// The picture rests on a hill above the card (a mound of soil) instead of floating mid-sky.
    var grounded = false
    /// Set where the screen reads itself when it opens (placement); the welcome and hand-off start their own reading.
    var arrivalKey: String? = nil
    @ViewBuilder var art: Art
    @ViewBuilder var foot: Foot

    /// The card's measured height: the hills are placed from it at every text size.
    @State private var cardHeight: CGFloat = 260
    /// MeadowSky puts the foot of the hills 80 pt below the room it reserves, so their tallest crest rises only about
    /// 80 pt above that foot, so it barely clears the room. This lifts them so the crests, and the mound resting on one,
    /// show well above the card.
    private let hillLift: CGFloat = 70

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The sky ignores the safe area, so the home-indicator inset is added to the room kept for the card.
                MeadowSky(topInset: 40, bottomInset: cardHeight + 8 + geo.safeAreaInsets.bottom + hillLift).ignoresSafeArea()
                // A screen that does not scroll squeezes its text once it is taller than the phone (the largest text size on
                // an iPhone SE), so it scrolls then; the margin under the clock sits outside the scroll view.
                ViewThatFits(in: .vertical) {
                    column
                    ScrollView { column }.padding(.top, 24)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var column: some View {
        VStack(spacing: 0) {
            art.frame(maxWidth: .infinity, minHeight: 150).frame(maxHeight: .infinity, alignment: grounded ? .bottom : .center)
                .padding(.bottom, grounded ? hillLift - 30 : 0)
            VStack(spacing: 14) {
                Text(title).roundedFont(titleSize, .heavy).foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
                HStack(spacing: 12) {
                    if speaks { SpeakerDot(text: spoken ?? FixedLines.stageText(title: title, line: line), arrivalKey: arrivalKey) }
                    Text(line).roundedFont(19, .semibold).foregroundColor(Theme.ink)
                        .multilineTextAlignment(speaks ? .leading : .center).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: speaks ? .leading : .center)
                        .accessibilityIdentifier(lineID)
                }
                foot
            }
            .padding(18).frame(maxWidth: .infinity)
            .paperCard()
            .background(GeometryReader { g in Color.clear.preference(key: CardHeightKey.self, value: g.size.height) })
            .onPreferenceChange(CardHeightKey.self) { cardHeight = $0 }
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
        .readableWidth()
    }
}

/// A mound of soil for the seed to sit on, with a sprout once it has grown.
struct SoilMound: View {
    var sprouted = false
    var body: some View {
        ZStack(alignment: .bottom) {
            Ellipse().fill(LinearGradient(colors: [Theme.soil, Theme.soilDark], startPoint: .top, endPoint: .bottom))
                .frame(width: 130, height: 44)
            if sprouted {
                Capsule().fill(Theme.leafDark).frame(width: 6, height: 40).offset(y: -30)
                LeafShape().fill(Theme.leaf).frame(width: 26, height: 12).rotationEffect(.degrees(-28)).offset(x: -14, y: -52)
                LeafShape().fill(Theme.leaf).frame(width: 26, height: 12).rotationEffect(.degrees(208)).offset(x: 14, y: -62)
            }
        }
        // The sprout rises about 70 pt above the soil: the frame holds it, so what sits above the mound stays clear of it.
        .frame(height: sprouted ? 96 : 44, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// The plain button for grown-up pages: a flat green bar with no raised edge, a full 44 pt target and more.
struct FlatButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.green))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}
