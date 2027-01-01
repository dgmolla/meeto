import SwiftUI
import MeadowEngine

/// Kids on this device (and in the family's iCloud when sync is on), then the iCloud, voice, feedback and privacy notes. Adding a kid happens here; a row opens that kid's page.
struct FamilyTab: View {
    @Binding var book: ProfileBook
    var done: BarItem
    var onSave: () -> Void
    var onRemove: (ChildProfile) -> Void
    var open: (GrownUpRoute) -> Void

    @Environment(\.openURL) private var openURL
    @State private var adding = false
    @State private var removing: ChildProfile?
    @AppStorage(SuccessCue.switchKey) private var soundsOn = SuccessCue.soundsDefault
    @AppStorage(FamilySyncController.switchKey) private var cloudOn = false
    @EnvironmentObject private var family: FamilySyncController
    @State private var confirmingCloudRemoval = false
    @State private var confirmingLeave = false
    @State private var nickname = ""
    @State private var age = 7
    @State private var error: String?
    #if DEBUG
    /// The mail URL Send feedback last handed to iOS, once iOS answered, for UI tests.
    @State private var handedMail: URL?
    #endif

    var body: some View {
        GrownUpPage(title: "Family", titleID: "manageTitle", leading: nil, trailing: done) {
            SettingsGroup(header: cloudOn ? "Kids in your family" : "Kids on this device",
                          footer: cloudOn ? (family.joined ? "Only a nickname, an age guess, progress and the plan, with any reward you write, are kept, on this device and in the family's iCloud." : "Only a nickname, an age guess, progress and the plan, with any reward you write, are kept, on this device and in your iCloud.")
                                          : "Up to \(ProfileBook.maxProfiles) kids. Only a nickname and an age guess are kept, on this device.",
                          footerID: "kidsFooter") {
                ForEach(Array(book.profiles.enumerated()), id: \.element.id) { index, p in
                    if index > 0 { RowDivider() }
                    SettingsRow(title: p.nickname, subtitle: p.ageGuess.map { "Age guess \($0)" }, chevron: true, id: "family-open-\(p.nickname)",
                                action: { open(.kid(p.id)) }) { KidAvatar(nickname: p.nickname, index: index, chosen: false, flat: true).accessibilityHidden(true) }
                    RowDivider()
                    StartingCheckRow(profile: p, id: "family-summary-\(p.nickname)") { open(.summary(p.id)) }
                    RowDivider()
                    SettingsRow(title: "Remove \(p.nickname)…", titleColor: .red, id: "family-remove-\(p.nickname)") { removing = p }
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
            SettingsGroup(header: "iCloud", footer: icloudFooter, footerID: "icloudFooter") {
                Toggle(isOn: Binding(get: { family.isOn }, set: { family.set($0) })) {
                    Text("Sync with iCloud").roundedFont(17, .semibold)
                }
                .tint(Theme.green)
                .disabled(!FamilySyncController.supported)
                .padding(.horizontal, 16).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("icloudSwitch")
                RowDivider()
                SettingsText(text: family.status.line, id: "icloudStatus", weight: .medium).foregroundColor(Theme.muted)
                    #if DEBUG
                    .overlay(alignment: .topLeading) {
                        if family.fetchesFinished > 0 {
                            Color.clear.frame(width: 1, height: 1).allowsHitTesting(false)
                                .accessibilityIdentifier("icloudFetchesDone").accessibilityLabel("\(family.fetchesFinished)")
                        }
                    }
                    #endif
                if family.joined {
                    RowDivider()
                    SettingsRow(title: family.leaving ? "Leaving…" : "Leave this family…", titleColor: .red, id: "familyLeave") { confirmingLeave = true }
                    if let error = family.removeError { SettingsText(text: error, id: "familyLeaveError", weight: .medium).foregroundColor(Theme.muted) }
                } else if cloudOn {
                    if FamilyInvites.available {
                        RowDivider()
                        SettingsRow(title: family.preparingInvite ? "Getting the invite ready…" : "Invite a grown-up…", subtitle: "They need an iPhone or iPad with iOS 17 or later.", chevron: true, id: "familyInvite") { family.prepareInvite() }
                        if let error = family.inviteError { SettingsText(text: error, id: "familyInviteError", weight: .medium).foregroundColor(Theme.muted) }
                    }
                    RowDivider()
                    SettingsRow(title: family.removing ? "Removing…" : "Remove Meadow's copy from iCloud…", titleColor: .red, id: "icloudRemove") { confirmingCloudRemoval = true }
                    if let error = family.removeError { SettingsText(text: error, id: "icloudRemoveError", weight: .medium).foregroundColor(Theme.muted) }
                }
            }
            SettingsGroup(header: "Voice", footer: "Questions are read aloud in the voice this device has. Sounds are a short chime when an answer is right and a short tune when the day is done; Bee's voice stays on either way.") {
                Toggle(isOn: $soundsOn) {
                    Text("Sounds").roundedFont(17, .semibold)
                }
                .tint(Theme.green)
                .padding(.horizontal, 16).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("soundsSwitch")
                RowDivider()
                DisclosureRow(title: "A better voice for reading questions",
                              text: "1. Open the Settings app.\n2. Tap Accessibility, then Spoken Content, then Voices.\n3. Choose a language and download an Enhanced or Premium voice.",
                              rowID: "voiceHint", textID: "voiceSteps")
            }
            SettingsGroup(header: "Feedback", footer: "Opens a mail to the Meadow support address with a short note. Your mail app sends it, and no nickname is in it.") {
                Button {
                    guard let url = FeedbackNote.mailURL else { return }
                    openURL(url) { _ in
                        #if DEBUG
                        handedMail = url
                        #endif
                    }
                } label: {
                    HStack(spacing: 12) {
                        Text("Send feedback").roundedFont(17, .semibold).foregroundColor(Theme.greenEdge)
                        Spacer(minLength: 8)
                        Image(systemName: "square.and.arrow.up").foregroundColor(Theme.greenEdge).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("sendFeedback")
                #if DEBUG
                // A simulator has no mail app, so iOS declines the mail and Meadow stays in front: UI tests see the press here instead.
                .overlay(alignment: .topLeading) {
                    if let handedMail { Color.clear.frame(width: 1, height: 1).accessibilityIdentifier("feedbackMailHanded").accessibilityLabel(handedMail.absoluteString) }
                }
                #endif
            }
            SettingsGroup(header: "Privacy") {
                if cloudOn {
                    SettingsRow(title: family.joined ? "On this device and in your family's iCloud" : "On this device and in your iCloud", subtitle: cloudPrivacy, id: "privacyNote")
                } else {
                    SettingsRow(title: "On this device only", subtitle: "No account. Meadow itself sends nothing. Only what a grown-up chooses to share leaves this device.", id: "privacyNote")
                }
            }
        }
        .alert("Remove \(removing?.nickname ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { kid in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { onRemove(kid) }
        } message: { _ in
            Text(cloudOn ? removeKidWarning : "Their progress and streak on this device will be deleted. This cannot be undone.")
        }
        .alert("Leave this family?", isPresented: $confirmingLeave) {
            Button("Cancel", role: .cancel) {}
            Button("Leave", role: .destructive) { family.leaveFamily() }
        } message: {
            Text("Sync turns off. Your kids stay on this device and stop matching the family's other devices.")
        }
        .sheet(item: $family.sharePrompt) { prompt in
            FamilyShareSheet(prompt: prompt) { family.sharePrompt = nil }
        }
        .alert("Remove Meadow's copy from iCloud?", isPresented: $confirmingCloudRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { family.removeCloudCopy() }
        } message: {
            Text(FamilyInvites.available ? "Sync turns off for everyone you invited too. Your kids stay on this device, and other devices keep what they have but stop matching."
                                         : "Sync turns off. Your kids stay on this device, and other devices keep what they have but stop matching.")
        }
    }

    private var icloudFooter: String {
        if family.joined { return "You joined another grown-up's family. Your kids' nicknames, age guesses, progress and the plan, with any reward you write, are kept in the iCloud of the grown-up who invited you, and every grown-up in the family can see and change them. Meadow has no server and cannot read them." }
        return FamilyInvites.available ? "Keeps your kids' nicknames, age guesses, progress and the plan, with any reward you write, in your own iCloud so your family's devices match. A grown-up you invite can see and change them there too. Meadow has no server and cannot read them."
                                       : "Keeps your kids' nicknames, age guesses, progress and the plan, with any reward you write, in your own iCloud so your family's devices on this Apple Account match. Meadow has no server and cannot read them."
    }

    private var cloudPrivacy: String {
        if family.joined { return "No Meadow account. Your kids' records are kept in the iCloud of the grown-up who invited you, which Meadow cannot read. Only grown-ups they invited can reach them." }
        return FamilyInvites.available ? "No Meadow account. Your kids' records are kept in your iCloud, which Meadow cannot read. Grown-ups you invite can reach them too."
                                       : "No Meadow account. Your kids' records are kept in your own iCloud, which Meadow cannot read. Only what a grown-up chooses to share goes anywhere else."
    }

    private var removeKidWarning: String {
        FamilyInvites.available ? "Their progress and streak will be deleted on this device, in iCloud and on every device in your family, including grown-ups you invited. This cannot be undone."
                                : "Their progress and streak will be deleted on this device, your other devices and your iCloud. This cannot be undone."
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

/// The note Send feedback puts in the mail: prompts and the app version, never a name or a kid's data.
enum FeedbackNote {
    /// The support address Send feedback writes to (the captain's choice, MDW-273).
    static let supportAddress = "dgmolla@gmail.com"

    static var mailURL: URL? {
        FeedbackMail.url(to: supportAddress, subject: "Meadow feedback", body: text)
    }

    static var text: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return """
        Meadow feedback (version \(version), build \(build))

        What worked well:

        What was confusing or got in the way:

        What would make it better for your family:
        """
    }
}
