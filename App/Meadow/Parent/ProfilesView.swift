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
    @State private var pendingRemoval: ChildProfile?
    @State private var openKid: ChildProfile?

    var body: some View {
        ScrollView {
        VStack(spacing: 14) {
            Text("Kids on this device").roundedFont(26, .heavy).accessibilityIdentifier("manageTitle")
            Text("Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.")
                .roundedFont(15, .semibold).foregroundColor(Theme.muted).multilineTextAlignment(.center)
            Text("Meadow reads questions aloud. For a more natural voice, download an Enhanced or Premium one in Settings, Accessibility, Spoken Content, Voices.")
                .roundedFont(14).foregroundColor(Theme.muted).multilineTextAlignment(.center)
                .accessibilityIdentifier("voiceHint")
            ForEach(book.profiles) { p in
                VStack(alignment: .leading, spacing: 4) {
                    kidRow(p)
                    Button { openKid = p } label: { Text("Open \(p.nickname)'s page").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge)
                        .accessibilityIdentifier("open-\(p.nickname)")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
            }
            if adding {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Nickname", text: $nickname).textFieldStyle(.roundedBorder).roundedFont(20)
                        .textContentType(.nickname).textInputAutocapitalization(.words).autocorrectionDisabled()
                        .submitLabel(.done).onSubmit { save() }
                        .onChange(of: nickname) { new in if new.count > 20 { nickname = String(new.prefix(20)) } }   // single-parameter form: the deployment target is below iOS 17   // the limit is enforced as they type
                        .accessibilityIdentifier("nicknameField")
                    Stepper("Age guess: \(age)", value: $age, in: ProfileBook.ageRange).roundedFont(17, .semibold)
                        .accessibilityIdentifier("ageStepper")
                    if let error { Text(error).roundedFont(14).foregroundColor(Theme.muted) }
                    Button("Save") { save() }.buttonStyle(PressableStyle()).roundedFont(20, .heavy).accessibilityIdentifier("saveProfile")
                }
                .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
            } else if book.canAdd {
                Button("Add a kid") { adding = true }.buttonStyle(PressableStyle()).roundedFont(20, .heavy)
                    .accessibilityIdentifier("addKid")
            } else {
                Text("That is the most kids for one device.").roundedFont(15, .semibold).foregroundColor(Theme.muted)
                    .accessibilityIdentifier("profilesFull")
            }
            Button { onClose() } label: { Text("Done").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .roundedFont(20, .heavy).foregroundColor(Theme.greenEdge)
                .accessibilityIdentifier("manageDone")
        }
        }
        .padding(20).foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
        .sheet(item: $openKid) { kid in
            ParentKidView(profile: kid, notifier: notifier) { changed in
                try? book.update(changed); onSave()
                Reminders.sync(changed, notifier: notifier, now: AppClock.now)
            } onRecheck: { kid in openKid = nil; onRecheck(kid) } onClose: { openKid = nil }
        }
        // alerts.md > Use the destructive style for an action people didn't deliberately choose; always a Cancel button.
        .alert("Remove \(pendingRemoval?.nickname ?? "this kid")?", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })) {
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
            Button("Remove", role: .destructive) {
                if let p = pendingRemoval { try? book.remove(id: p.id); onSave() }
                pendingRemoval = nil
            }
        } message: {
            Text("Their progress and streak on this device will be deleted. This cannot be undone.")
        }
    }

    /// Nickname, age guess and Remove: side by side when they fit on one line, stacked when they do not, so a large
    /// text size never cuts the nickname or breaks Remove mid-word (typography.md > Consider adjusting your layout at large font sizes).
    private func kidRow(_ p: ChildProfile) -> some View {
        let name = Text(p.nickname).roundedFont(20, .heavy).accessibilityIdentifier("name-\(p.nickname)")
        let age = p.ageGuess.map { Text("age guess \($0)").roundedFont(14).foregroundColor(Theme.muted) }
        // The 44 pt frame sits inside the label so all of it is the tap target; outside the button it would only space the layout.
        let remove = Button { pendingRemoval = p } label: { Text("Remove").frame(minWidth: 64, minHeight: 44).contentShape(Rectangle()) }
            .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge)
            .accessibilityLabel("Remove \(p.nickname)").accessibilityIdentifier("remove-\(p.nickname)")
        return ViewThatFits(in: .horizontal) {
            HStack { name; age; Spacer(); remove }
            VStack(alignment: .leading, spacing: 4) { name; age; remove }
        }
    }

    private func save() {
        do {
            try book.add(nickname: nickname, ageGuess: age)   // no invented progress: "let's see where you are" finds the start
            nickname = ""; adding = false; error = nil; onSave()
        } catch ProfileBook.BookError.invalidNickname { self.error = "Please type a nickname (1 to 20 letters)." }
        catch { self.error = "That did not save." }
    }
}
