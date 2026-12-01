import SwiftUI
import MeadowEngine

/// Adding and removing kids. Reached only through the parental gate.
struct ManageProfilesView: View {
    @Binding var book: ProfileBook
    var onSave: () -> Void
    var onClose: () -> Void

    @State private var adding = false
    @State private var nickname = ""
    @State private var age = 7
    @State private var error: String?
    @State private var pendingRemoval: ChildProfile?
    @State private var summaryFor: ChildProfile?

    var body: some View {
        ScrollView {
        VStack(spacing: 14) {
            Text("Kids on this device").roundedFont(26, .heavy).accessibilityIdentifier("manageTitle")
            Text("Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.")
                .roundedFont(15, .semibold).foregroundColor(Theme.muted).multilineTextAlignment(.center)
            ForEach(book.profiles) { p in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(p.nickname).roundedFont(20, .heavy).lineLimit(1)
                        if let a = p.ageGuess { Text("age guess \(a)").roundedFont(14).foregroundColor(Theme.muted) }
                        Spacer()
                        Button("Remove") { pendingRemoval = p }
                            .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge).frame(minWidth: 64, minHeight: 44)
                            .accessibilityLabel("Remove \(p.nickname)").accessibilityIdentifier("remove-\(p.nickname)")
                    }
                    if p.placement != nil {
                        Button("Where \(p.nickname) starts") { summaryFor = p }
                            .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge).frame(minHeight: 44)
                            .accessibilityIdentifier("summary-\(p.nickname)")
                    } else {
                        Text("Placement not done yet").roundedFont(14).foregroundColor(Theme.muted)
                    }
                    // A rest day (sick day, birthday): today does not break the streak. Finishing a session anyway still earns its rewards.
                    if p.rewards.hasRestDay(Date()) {
                        Text("Rest day today. The streak stays safe, and a session still earns its rewards.").roundedFont(14, .semibold).foregroundColor(Theme.muted)
                            .accessibilityIdentifier("restGranted-\(p.nickname)")
                    } else {
                        Button("Give \(p.nickname) a rest day today") {
                            var changed = p
                            changed.rewards.grantRestDay(Date())
                            try? book.update(changed); onSave()
                        }
                        .roundedFont(16, .heavy).foregroundColor(Theme.greenEdge).frame(minHeight: 44)
                        .accessibilityIdentifier("rest-\(p.nickname)")
                    }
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
            Button("Done") { onClose() }.roundedFont(20, .heavy).foregroundColor(Theme.greenEdge)
                .frame(minHeight: 44).accessibilityIdentifier("manageDone")
        }
        }
        .padding(20).foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
        .sheet(item: $summaryFor) { PlacementSummaryView(profile: $0) { summaryFor = nil } }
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

    private func save() {
        do {
            try book.add(nickname: nickname, ageGuess: age)   // no invented progress: "let's see where you are" finds the start
            nickname = ""; adding = false; error = nil; onSave()
        } catch ProfileBook.BookError.invalidNickname { self.error = "Please type a nickname (1 to 20 letters)." }
        catch { self.error = "That did not save." }
    }
}
