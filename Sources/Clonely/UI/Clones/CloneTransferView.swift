import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum BackupPanel {
    private static let type = UTType(filenameExtension: CloneBackup.fileExtension)
        ?? UTType(exportedAs: "io.coreify.clonely.backup")

    static func chooseFile() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func chooseDestination(for clone: Clone) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = (CloneBackup.fileName(for: clone) as NSString).deletingPathExtension
        return panel.runModal() == .OK ? panel.url : nil
    }
}

struct CloneTransferView: View {
    let request: TransferRequest
    let dismiss: () -> Void

    var body: some View {
        Group {
            switch request.kind {
            case .duplicate(let clone): DuplicateForm(clone: clone, dismiss: dismiss)
            case .backUp(let clone): BackupForm(clone: clone, dismiss: dismiss)
            case .restore(let file): RestoreForm(file: file, dismiss: dismiss)
            }
        }
        .frame(width: 460)
    }
}

private struct DuplicateForm: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone
    let dismiss: () -> Void
    @State private var name = ""
    @State private var problem: String?
    @State private var isFinished = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        TransferForm(title: "Duplicate \(clone.name)",
                     message: "The new clone starts with the same sign-in, settings and icon. The first one stays as it is.",
                     problem: problem, progress: "Duplicating\u{2026}", button: "Duplicate",
                     canContinue: state.problem(withName: name) == nil, action: duplicate, dismiss: dismiss) {
            InputField(prompt: "Name", text: $name, startsFocused: true, onSubmit: duplicate) {}
            if !name.isEmpty, !isFinished { NameProblem(name: name) }
            TransferNote(text: "Want another account in the clone? Both share one sign-in at first, so signing out in the clone can sign out \(clone.name) too. For a clean start, make a new clone instead.")
        }
        .onAppear { name = state.suggestedCopyName(for: clone) }
    }

    private func duplicate() {
        guard !state.isProcessing, state.problem(withName: name) == nil else { return }
        problem = nil
        isFinished = true
        Task {
            problem = await state.duplicate(clone, name: trimmedName)
            isFinished = problem == nil
            if isFinished { dismiss() }
        }
    }
}

private struct BackupForm: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone
    let dismiss: () -> Void
    @State private var password = ""
    @State private var repeated = ""
    @State private var isShown = false
    @State private var savesPassword = true
    @State private var problem: String?
    @State private var saved: (file: URL, isInKeychain: Bool)?

    private var isReady: Bool { PasswordRule.accepts(password) && repeated == password }

    private var note: String {
        savesPassword
            ? "Clonely fills it in when you restore on this Mac. You can also find it in Keychain Access by searching for Clonely. For another Mac, write it down too."
            : "Clonely can\u{2019}t recover a forgotten password. Anyone with the file and the password can use this sign-in, so keep both safe."
    }

    var body: some View {
        if let saved {
            ClonelyDialog(icon: AppIconStore.shared.icon(for: clone.installedBundle.path), title: "Backup saved", message: summary(saved),
                       actions: [
                           DialogAction("Show in Finder") {
                               NSWorkspace.shared.activateFileViewerSelecting([saved.file])
                               dismiss()
                           },
                           DialogAction("Done", kind: .primary, role: .confirm, perform: dismiss),
                       ])
        } else {
            TransferForm(title: "Back up \(clone.name)",
                         message: "Saves its sign-in, settings and history in one file, locked with a password you choose.",
                         problem: problem, progress: "Backing up\u{2026}", button: "Choose where to save\u{2026}",
                         canContinue: isReady, action: save, dismiss: dismiss) {
                InputField(prompt: "Password", text: $password,
                           startsFocused: true, secretIsShown: $isShown) {}
                InputField(prompt: "Repeat the password", text: $repeated, secretIsShown: $isShown, onSubmit: save) {}
                PasswordChecklist(password: password, repeated: repeated)
                HStack(spacing: 12) {
                    Text("Save the password in Keychain").font(Typeface.medium()).foregroundStyle(Palette.text)
                        .accessibilityHidden(true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { savesPassword.toggle() }
                    Toggle("Save the password in Keychain", isOn: $savesPassword).toggleStyle(PillToggleStyle())
                }
                .padding(.vertical, 4)
                TransferNote(text: note)
            }
        }
    }

    private func summary(_ saved: (file: URL, isInKeychain: Bool)) -> String {
        let contents = "\(saved.file.lastPathComponent) holds the sign-in, settings and history of \(clone.name)."
        if saved.isInKeychain {
            return "\(contents) Its password is in your Keychain as \u{201C}\(BackupKeychain.label(for: clone.name))\u{201D}."
        }
        if savesPassword {
            return "\(contents) The password couldn\u{2019}t be saved in your Keychain, so write it down. You need it to restore the backup."
        }
        return "\(contents) You need its password to restore it."
    }

    private func save() {
        guard !state.isProcessing, isReady,
              let file = BackupPanel.chooseDestination(for: clone) else { return }
        problem = nil
        Task {
            switch await state.backUp(clone, password: password, to: file, savingPassword: savesPassword) {
            case .saved(let isInKeychain): saved = (file, isInKeychain)
            case .backupError(let reason): problem = reason
            }
        }
    }
}

private struct PasswordChecklist: View {
    let password: String
    let repeated: String

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            GridRow {
                passwordRequirement(.length)
                passwordRequirement(.letter)
            }
            GridRow {
                passwordRequirement(.numberOrSymbol)
                item("Both passwords match", isMet: !password.isEmpty && password == repeated)
            }
        }
        .padding(.horizontal, 4)
    }

    private func passwordRequirement(_ rule: PasswordRule) -> some View { item(rule.title, isMet: rule.isMet(by: password)) }

    private func item(_ title: String, isMet: Bool) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().strokeBorder(Palette.borderStrong, lineWidth: 1.5).opacity(isMet ? 0 : 1)
                ClonelyGlyph(name: .check, size: 16).foregroundStyle(Palette.accent).opacity(isMet ? 1 : 0)
            }
            .frame(width: 16, height: 16)
            Text(title).font(Typeface.body(.small)).foregroundStyle(isMet ? Palette.text : Palette.muted)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isMet ? "Done" : "Not yet")
    }
}

private struct RestoreForm: View {
    @EnvironmentObject private var state: MainViewModel
    let file: URL
    let dismiss: () -> Void
    @State private var password = ""
    @State private var isShown = false
    @State private var problem: String?
    @State private var savedPassword: UUID?

    var body: some View {
        TransferForm(title: "Restore a backup",
                     message: "Adds the clone in \u{201C}\(file.lastPathComponent)\u{201D} next to the ones you have. Nothing is replaced.",
                     problem: problem, progress: "Restoring\u{2026}", button: "Restore",
                     canContinue: !password.isEmpty, action: restore, dismiss: dismiss) {
            InputField(prompt: "Password of the backup", text: $password, startsFocused: true, secretIsShown: $isShown, onSubmit: restore) {}
            if savedPassword != nil {
                Button("Use the password from Keychain", action: fillIn)
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
            }
            TransferNote(text: "On another Mac, some apps ask you to sign in again.")
        }
        .onAppear {
            savedPassword = CloneBackup.identifier(of: file).flatMap { BackupKeychain().hasPassword(for: $0) ? $0 : nil }
        }
    }

    private func fillIn() {
        guard let savedPassword else { return }
        if let found = BackupKeychain().password(for: savedPassword) {
            password = found
            problem = nil
        } else {
            problem = "macOS didn\u{2019}t allow Clonely to read the saved password. Try again and choose Allow, or type it in."
        }
    }

    private func restore() {
        guard !state.isProcessing, !password.isEmpty else { return }
        problem = nil
        Task {
            problem = await state.restore(file, password: password)
            if problem == nil { dismiss() }
        }
    }
}

private struct TransferNote: View {
    let text: String

    var body: some View {
        CloneMessage(text: text, glyph: .about, tint: Palette.muted, fill: Palette.surface, ink: Palette.muted)
    }
}

private struct TransferForm<Fields: View>: View {
    @EnvironmentObject private var state: MainViewModel
    let title: String
    let message: String
    let problem: String?
    let progress: String
    let button: String
    let canContinue: Bool
    let action: () -> Void
    let dismiss: () -> Void
    @ViewBuilder let fields: Fields

    var body: some View {
        FormDialog(revealing: problem) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .heading(.dialog)
                        .accessibilityAddTraits(.isHeader)
                    Text(message).font(Typeface.body()).foregroundStyle(Palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 8) {
                    fields
                    if let problem {
                        CloneMessage(text: problem).id(FormMark.problem)
                    }
                }
                .disabled(state.isProcessing)
            }
        } footer: {
            HStack(spacing: 8) {
                if state.isProcessing {
                    ProgressView().controlSize(.small)
                    Text(progress).font(Typeface.body()).foregroundStyle(Palette.muted)
                }
                Spacer()
                Button("Cancel", action: dismiss)
                    .buttonStyle(PillButtonStyle(kind: .quiet))
                    .keyboardShortcut(.cancelAction)
                    .disabled(state.isProcessing)
                Button(button, action: action)
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(state.isProcessing || !canContinue)
            }
        }
    }
}
