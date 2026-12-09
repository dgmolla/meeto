import SwiftUI
import MeadowEngine

/// Kids on this device, then the voice and privacy notes. Adding a kid happens here; a row opens that kid's page.
struct FamilyTab: View {
    @Binding var book: ProfileBook
    var done: BarItem
    var onSave: () -> Void
    var open: (String) -> Void

    @State private var adding = false
    @State private var nickname = ""
    @State private var age = 7
    @State private var error: String?

    var body: some View {
        GrownUpPage(title: "Family", titleID: "familyTitle", leading: nil, trailing: done) {
            SettingsGroup(header: "Kids on this device",
                          footer: "Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.") {
                ForEach(Array(book.profiles.enumerated()), id: \.element.id) { index, p in
                    if index > 0 { RowDivider() }
                    SettingsRow(title: p.nickname, chevron: true, id: "family-open-\(p.nickname)",
                                action: { open(p.id) }) { KidAvatar(nickname: p.nickname, index: index, chosen: false, flat: true).accessibilityHidden(true) }
                }
                if !book.profiles.isEmpty { RowDivider() }
                if adding {
                    addForm
                } else if book.canAdd {
                    SettingsRow(title: "Add a kid", titleColor: Theme.greenEdge, id: "addKid", action: { adding = true }) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundColor(Theme.green).accessibilityHidden(true)
                    }
                } else {
                    SettingsText(text: "That is the most kids for one device.", id: "profilesFull", weight: .medium).foregroundColor(Theme.muted)
                }
            }
            SettingsGroup(header: "Voice") {
                SettingsRow(title: "Read questions aloud",
                            subtitle: "For a more natural voice, download an Enhanced or Premium one in Settings, Accessibility, Spoken Content, Voices.",
                            id: "voiceHint")
            }
            SettingsGroup(header: "Privacy") {
                SettingsRow(title: "On this device only", subtitle: "No account. Nothing leaves this device.", id: "privacyNote")
            }
        }
    }

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Nickname", text: $nickname).textFieldStyle(.roundedBorder).roundedFont(20)
                .textContentType(.nickname).textInputAutocapitalization(.words).autocorrectionDisabled()
                .submitLabel(.done).onSubmit { save() }
                .onChange(of: nickname) { new in if new.count > 20 { nickname = String(new.prefix(20)) } }   // single-parameter form: the deployment target is below iOS 17   // the limit is enforced as they type
                .accessibilityIdentifier("nicknameField")
            Stepper("Age guess: \(age)", value: $age, in: ProfileBook.ageRange).roundedFont(17, .semibold)
                .accessibilityIdentifier("ageStepper")
            if let error { Text(error).roundedFont(14).foregroundColor(Theme.muted) }
            Button("Save") { save() }.buttonStyle(FlatActionStyle(primary: true)).roundedFont(18, .heavy).accessibilityIdentifier("saveProfile")
        }
        .padding(16)
    }

    private func save() {
        do {
            try book.add(nickname: nickname, ageGuess: age)   // no invented progress: "let's see where you are" finds the start
            nickname = ""; adding = false; error = nil; onSave()
        } catch ProfileBook.BookError.invalidNickname { self.error = "Please type a nickname (1 to 20 letters)." }
        catch { self.error = "That did not save." }
    }
}
