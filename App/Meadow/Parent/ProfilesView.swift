import SwiftUI
import MeadowEngine

/// Adding and removing kids. Reached only through the parental gate.
struct ManageProfilesView: View {
    @Binding var book: ProfileBook
    var notifier: LocalNotifier
    var onRecheck: (ChildProfile) -> Void = { _ in }
    var onSave: () -> Void
    var onClose: () -> Void

    @State private var adding = false
    @State private var nickname = ""
    @State private var age = 7
    @State private var error: String?
    @State private var openKid: ChildProfile?

    var body: some View {
        GrownUpPage(title: "Grown-ups", titleID: "manageTitle", leading: nil,
                    trailing: BarItem(label: "Done", id: "manageDone", emphasis: true, action: onClose)) {
            SettingsGroup(header: "Kids on this device",
                          footer: "Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.") {
                ForEach(Array(book.profiles.enumerated()), id: \.element.id) { index, p in
                    if index > 0 { RowDivider() }
                    SettingsRow(title: p.nickname, subtitle: p.grownUpStatus(now: AppClock.now), chevron: true, id: "open-\(p.nickname)",
                                action: { openKid = p }) { KidAvatar(nickname: p.nickname, index: index, chosen: false, flat: true).accessibilityHidden(true) }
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
        .sheet(item: $openKid) { kid in
            ParentKidView(profile: kid, notifier: notifier) { changed in
                try? book.update(changed); onSave()
                Reminders.sync(changed, notifier: notifier, now: AppClock.now)
            } onRecheck: { kid in openKid = nil; onRecheck(kid) } onRemove: { kid in
                try? book.remove(id: kid.id); onSave(); openKid = nil
            } onClose: { openKid = nil }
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
