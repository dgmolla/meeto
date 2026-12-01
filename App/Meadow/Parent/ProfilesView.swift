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

    var body: some View {
        VStack(spacing: 14) {
            Text("Kids on this device").font(.rounded(26, .heavy)).accessibilityIdentifier("manageTitle")
            Text("Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.")
                .font(.rounded(15, .semibold)).foregroundColor(Theme.muted).multilineTextAlignment(.center)
            ForEach(book.profiles) { p in
                HStack {
                    Text(p.nickname).font(.rounded(20, .heavy))
                    if let a = p.ageGuess { Text("age guess \(a)").font(.rounded(14)).foregroundColor(Theme.muted) }
                    Spacer()
                    Button("Remove") { try? book.remove(id: p.id); onSave() }
                        .font(.rounded(16, .heavy)).foregroundColor(Theme.greenEdge).frame(minWidth: 64, minHeight: 44)
                        .accessibilityLabel("Remove \(p.nickname)").accessibilityIdentifier("remove-\(p.nickname)")
                }
                .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
            }
            if adding {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Nickname", text: $nickname).textFieldStyle(.roundedBorder).font(.rounded(20))
                        .accessibilityIdentifier("nicknameField")
                    Stepper("Age guess: \(age)", value: $age, in: ProfileBook.ageRange).font(.rounded(17, .semibold))
                        .accessibilityIdentifier("ageStepper")
                    if let error { Text(error).font(.rounded(14)).foregroundColor(Theme.muted) }
                    Button("Save") { save() }.buttonStyle(PressableStyle()).font(.rounded(20, .heavy)).accessibilityIdentifier("saveProfile")
                }
                .padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
            } else if book.canAdd {
                Button("Add a kid") { adding = true }.buttonStyle(PressableStyle()).font(.rounded(20, .heavy))
                    .accessibilityIdentifier("addKid")
            } else {
                Text("That is the most kids for one device.").font(.rounded(15, .semibold)).foregroundColor(Theme.muted)
                    .accessibilityIdentifier("profilesFull")
            }
            Spacer()
            Button("Done") { onClose() }.font(.rounded(20, .heavy)).foregroundColor(Theme.greenEdge)
                .frame(minHeight: 44).accessibilityIdentifier("manageDone")
        }
        .padding(20).foregroundColor(Theme.ink)
        .background(Theme.cream.ignoresSafeArea())
    }

    private func save() {
        do {
            try book.add(nickname: nickname, ageGuess: age, records: PlacementStub.synthetic().records)   // placement is a stub until the real placement ships
            nickname = ""; adding = false; error = nil; onSave()
        } catch ProfileBook.BookError.invalidNickname { self.error = "Please type a nickname (1 to 20 letters)." }
        catch { self.error = "That did not save." }
    }
}
