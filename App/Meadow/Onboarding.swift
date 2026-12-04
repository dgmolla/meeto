import SwiftUI
import MeadowEngine

/// First run: Welcome, a grown-up sets up (behind the parental gate), the first kid, "Pass the phone", then placement.
/// It shows only while the device has no kid, and it hands over to placement with no dead end.
/// Only a nickname and an age guess are kept, on this device. No accounts, no notification prompt.
struct OnboardingFlow: View {
    /// Saves the first kid. Throws a `ProfileBook.BookError` when the form is not valid.
    var addKid: (_ nickname: String, _ age: Int) throws -> Void
    /// The kid is ready: start "Let's see where you are".
    var begin: () -> Void

    enum Step: Equatable { case welcome, gate, form, handoff(String) }
    @State private var step: Step = .welcome

    var body: some View {
        Group {
            switch step {
            case .welcome:
                WelcomeStep { step = .gate }
            case .gate:
                ParentalGate(title: "A grown-up sets up", onPass: { step = .form }, onCancel: { step = .welcome })
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            case .form:
                FirstKidForm(onSave: { name, age in
                    try addKid(name, age)
                    step = .handoff(BookNickname.clean(name))
                }, onBack: { step = .welcome })
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            case .handoff(let name):
                HandoffStep(name: name, ready: begin)
            }
        }
    }
}

enum BookNickname {
    static func clean(_ raw: String) -> String { ProfileBook.cleanNickname(raw) ?? raw }
}

private struct WelcomeStep: View {
    var next: () -> Void
    static let line = "Hi! I'm your guide. Meadow is a quiet place where your math grows, one flower at a time."

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            GuideView(size: 110)
            Text("meadow").roundedFont(40, .heavy).foregroundColor(Theme.ink).accessibilityIdentifier("welcomeTitle")
            Text(Self.line)
                .roundedFont(20, .semibold).foregroundColor(Theme.ink)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
                .accessibilityIdentifier("welcomeLine")
            Spacer()
            Button("A grown-up sets up") { next() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .padding(.horizontal, 28).padding(.bottom, 16)
                .accessibilityIdentifier("welcomeStart")
        }
        .readableWidth()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { Speaker.shared.say(Self.line) }
    }
}

/// The friendlier add-a-kid form: a nickname and a big age stepper. Nothing else is asked.
private struct FirstKidForm: View {
    var onSave: (String, Int) throws -> Void
    var onBack: () -> Void
    @State private var nickname = ""
    @State private var age = 7
    @State private var message: String?
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Text("Who is going to play?").roundedFont(28, .heavy).multilineTextAlignment(.center)
                    .accessibilityIdentifier("formTitle")
                TextField("A nickname", text: $nickname)
                    .roundedFont(24, .bold).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).frame(minHeight: 60)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.tileEdge, lineWidth: 2))
                    .textContentType(.nickname).textInputAutocapitalization(.words).autocorrectionDisabled()
                    .submitLabel(.done).focused($focused).onSubmit { focused = false }
                    .onChange(of: nickname) { new in message = nil; if new.count > 20 { nickname = String(new.prefix(20)) } }   // single-parameter form: iOS 16 target
                    .accessibilityIdentifier("nicknameField")
                VStack(spacing: 10) {
                    Text("How old are they?").roundedFont(20, .heavy)
                    HStack(spacing: 22) {
                        stepButton("minus", label: "Younger", id: "ageMinus") { if age > ProfileBook.ageRange.lowerBound { age -= 1 } }
                        Text("\(age)").roundedFont(56, .heavy).frame(minWidth: 90)
                            .accessibilityLabel("Age \(age)").accessibilityIdentifier("ageValue")
                        stepButton("plus", label: "Older", id: "agePlus") { if age < ProfileBook.ageRange.upperBound { age += 1 } }
                    }
                    Text("A guess is fine. It only picks where to begin.").roundedFont(15, .semibold).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                if let message { Text(message).roundedFont(16, .semibold).foregroundColor(Theme.ink).accessibilityIdentifier("formError") }
                Text("Only a nickname and an age are kept, on this device.").roundedFont(14, .semibold).foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
                Button("Save") { save() }.buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                    .accessibilityIdentifier("formSave")
                Button { onBack() } label: { Text("Back").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .roundedFont(18, .heavy).foregroundColor(Theme.greenEdge)
                    .accessibilityIdentifier("formBack")
            }
            .padding([.horizontal, .bottom], 24)
        }
        // The top margin sits outside the scroll view: one that meets the top of the safe area draws what it scrolls under
        // the clock and battery.
        .padding(.top, 24)
        .scrollDismissesKeyboard(.interactively)   // the Save button can be reached on a small phone with the keyboard up
        .foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
    }

    private func stepButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 26, weight: .heavy)).foregroundColor(.white)
                .frame(width: 64, height: 64).background(Circle().fill(Theme.green))
        }
        .accessibilityLabel(label).accessibilityIdentifier(id)
    }

    private func save() {
        focused = false
        do { try onSave(nickname, age) }
        catch ProfileBook.BookError.invalidNickname { message = "Please type a nickname (1 to 20 letters)." }
        catch { message = "That did not save. Please try again." }
    }
}

/// "Pass the phone to Leo": the grown-up hands the device over before the first questions.
private struct HandoffStep: View {
    var name: String
    var ready: () -> Void
    private var line: String { "Pass the phone to \(name)." }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            GuideView(size: 110)
            Text(line).roundedFont(32, .heavy).foregroundColor(Theme.ink).multilineTextAlignment(.center)
                .padding(.horizontal, 24).accessibilityIdentifier("handoffTitle")
            Text("Hi, \(name)! Let's see where you are. There is no wrong way to do it.")
                .roundedFont(18, .semibold).foregroundColor(Theme.ink).multilineTextAlignment(.center).padding(.horizontal, 28)
            Spacer()
            Button("I'm ready") { ready() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .padding(.horizontal, 28).padding(.bottom, 16)
                .accessibilityIdentifier("handoffReady")
        }
        .readableWidth()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { Speaker.shared.say(line) }
    }
}
