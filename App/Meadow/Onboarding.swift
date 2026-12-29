import SwiftUI
import MeadowEngine

/// First run: Welcome, a grown-up sets up (behind the parental gate), the first kid, "Pass the phone", then placement.
/// It shows only while the device has no kid, and it hands over to placement with no dead end.
/// A nickname, an age guess, progress and the plan are kept on this device, and in the family's iCloud once a grown-up turns sync on. No accounts, no notification prompt.
struct OnboardingFlow: View {
    /// Saves the first kid. Throws a `ProfileBook.BookError` when the form is not valid.
    var addKid: (_ nickname: String, _ age: Int) throws -> Void
    /// The kid is ready: start "Let's see where you are".
    var begin: () -> Void
    /// A grown-up says this family already uses Meadow on another device: turn on iCloud sync and wait for the kids.
    var useFamily: () -> Void = {}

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
                }, onBack: { step = .welcome }, useFamily: useFamily)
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
    static let line = FixedLines.welcome

    var body: some View {
        StageScreen(title: FixedLines.welcomeTitle, titleID: "welcomeTitle", titleSize: 42, line: Self.line, lineID: "welcomeLine") {
            GuideView(size: 130)
        } foot: {
            Button("A grown-up sets up") { next() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("welcomeStart")
        }
        .onAppear { Speaker.shared.say(Self.line) }
    }
}

/// The add-a-kid page for the grown-up: plain system-style bar and sections in Meadow's colors. A nickname and one tap on an age.
private struct FirstKidForm: View {
    var onSave: (String, Int) throws -> Void
    var onBack: () -> Void
    var useFamily: () -> Void
    @EnvironmentObject private var family: FamilySyncController
    @State private var nickname = ""
    @State private var age = 7
    @State private var message: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // The bar sits above the scroll view, so the page never scrolls under the clock and battery.
            // Back, the title, and an unseen twin of Back so the title stays centred. At the largest text sizes the three
            // do not fit one row, so the title is dropped there: the page's own heading names the step.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    backButton
                    Spacer(minLength: 8)
                    Text("Add a kid").roundedFont(17, .bold).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    backButton.hidden().accessibilityHidden(true)
                }
                HStack { backButton; Spacer() }
            }
            .padding(.horizontal, 12)
            // With the keyboard up the page above it is short and the nickname field sits in the bottom fade, so the fade waits for the keyboard to go.
            FadingScrollView(fadesAtBottom: !focused) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Who's playing?").roundedFont(32, .heavy).accessibilityIdentifier("formTitle").padding(.bottom, 6)
                    sectionLabel("Nickname")
                    TextField("A nickname", text: $nickname)
                        .roundedFont(22, .bold)
                        .padding(.horizontal, 16).frame(minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        .textContentType(.nickname).textInputAutocapitalization(.words).autocorrectionDisabled()
                        .submitLabel(.done).focused($focused).onSubmit { focused = false }
                        .onChange(of: nickname) { new in message = nil; if new.count > 20 { nickname = String(new.prefix(20)) } }   // single-parameter form: iOS 16 target
                        .accessibilityIdentifier("nicknameField")
                    note("Only a nickname. No real name needed.")
                    sectionLabel("Age").padding(.top, 10)
                    // Two rows of five in a plain grid, not a lazy one: every age exists when the page scrolls on a small phone.
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(Array(stride(from: ProfileBook.ageRange.lowerBound, through: ProfileBook.ageRange.upperBound, by: 5)), id: \.self) { first in
                            GridRow {
                                ForEach(first..<min(first + 5, ProfileBook.ageRange.upperBound + 1), id: \.self) { n in ageChip(n) }
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                    note("A guess is fine. It only picks where to begin.")
                    note(family.isOn ? "Only a nickname, an age guess, progress and the plan, with any reward you write, are kept, on this device and in your iCloud." : "Only a nickname and an age are kept, on this device.").padding(.top, 14)
                    if FamilySyncController.supported { familyLink }
                    if let message { Text(message).roundedFont(16, .semibold).accessibilityIdentifier("formError").padding(.top, 6) }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        // Save stays under the page and rides above the keyboard, so a small phone can always reach it.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Save") { save() }.buttonStyle(FlatButtonStyle()).roundedFont(20, .heavy)
                .accessibilityIdentifier("formSave")
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
            .background(Theme.cream)
        }
        .foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
    }

    /// For a grown-up who set Meadow up on another device with the same Apple Account: iCloud brings the kids here.
    private var familyLink: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { focused = false; useFamily() } label: {
                Text("This family already uses Meadow").roundedFont(17, .semibold).foregroundColor(Theme.greenEdge)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityIdentifier("familyAlreadyUses")
            if family.isOn { note(family.status.line).accessibilityIdentifier("familyAlreadyUsesStatus") }
        }
        .padding(.top, 8)
    }

    private var backButton: some View {
        Button { onBack() } label: {
            HStack(spacing: 2) { Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)); Text("Back") }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .roundedFont(17, .semibold).foregroundColor(Theme.greenEdge)
        .accessibilityIdentifier("formBack")
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased()).roundedFont(13, .bold).foregroundColor(Theme.muted).padding(.leading, 4)
    }

    private func note(_ text: String) -> some View {
        Text(text).roundedFont(14, .semibold).foregroundColor(Theme.muted).padding(.leading, 4)
    }

    /// One tap on a number picks the age. The chosen one is green; the rest stay plain, and none is greyed out.
    private func ageChip(_ n: Int) -> some View {
        Button { age = n } label: {
            Text("\(n)").roundedFont(22, .heavy).lineLimit(1).minimumScaleFactor(0.5)   // a two-digit age never wraps at the largest text size
                .foregroundColor(age == n ? .white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(age == n ? Theme.green : Theme.cream))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Age \(n)")
        .accessibilityAddTraits(age == n ? .isSelected : [])
        .accessibilityIdentifier("age-\(n)")
    }

    /// A saved kid replaces the form while the nickname field still has focus, so the keyboard leaves with the form and
    /// nothing animates. Dropping focus first would make the keyboard's hide animation resize the form as Pass the phone
    /// replaces it, which cuts those UIKit animations off; now and then UIKit reports one started twice and stopped once,
    /// and XCUITest then never sees the app idle and waits out 60 s at every later step (2 of 120 saves on a simulator).
    /// Focus drops only when the form stays, so the keyboard uncovers the message.
    private func save() {
        do { try onSave(nickname, age) }
        catch ProfileBook.BookError.invalidNickname { focused = false; message = "Please type a nickname (1 to 20 letters)." }
        catch { focused = false; message = "That did not save. Please try again." }
    }
}

/// "Pass the phone to Leo": the grown-up hands the device over before the first questions.
private struct HandoffStep: View {
    var name: String
    var ready: () -> Void
    private var title: String { FixedLines.handoffTitle(name: name) }
    private var line: String { FixedLines.handoff(name: name) }

    var body: some View {
        StageScreen(title: title, titleID: "handoffTitle", line: line, lineID: "handoffLine", spoken: line) {
            GuideView(size: 110)
                .padding(36).background(Circle().fill(Theme.paper.opacity(0.9)))
        } foot: {
            Button("I'm ready") { ready() }
                .buttonStyle(PressableStyle()).roundedFont(22, .heavy)
                .accessibilityIdentifier("handoffReady")
        }
        .onAppear { Speaker.shared.say(line) }
    }
}
