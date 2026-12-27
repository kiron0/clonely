import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI
import UniformTypeIdentifiers

struct NewCloneView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore
    let request: NewCloneRequest
    let dismiss: () -> Void

    @State private var extraApps: [AppSupport] = []
    @State private var choice: AppSupport?
    @State private var name = ""
    @State private var proposedTitle = ""
    @State private var icon: IconDraft
    @State private var problem: String?
    @State private var isFinished = false
    @State private var firstClone: Clone?
    @State private var kept: [KeptData] = []
    @State private var usesKeptData = false
    @State private var query = ""

    init(request: NewCloneRequest, dismiss: @escaping () -> Void) {
        self.request = request
        self.dismiss = dismiss
        _icon = State(initialValue: IconDraft(mode: ConfigStore.shared.startingIcon(forFirstClone: request.isFirst)))
    }

    private var apps: [AppSupport] { state.installedApps + extraApps.filter { !state.installedApps.map(\.id).contains($0.id) } }
    private var supported: [AppSupport] { apps.filter { $0.isSupported && $0.matches(query) } }
    private var unsupported: [AppSupport] { apps.filter { !$0.isSupported && $0.matches(query) } }
    private var sourceURL: URL? { choice.flatMap { $0.isSupported ? $0.url : nil } }
    private var iconChoice: ArtworkChoice? { icon.choice(for: trimmedName, of: choice?.name ?? "") }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private var keptMatch: KeptData? { kept.first { $0.matches(name: trimmedName, sourceID: choice?.applicationID) } }
    private var reusedData: KeptData? { usesKeptData ? keptMatch : nil }
    private var start: String { reusedData == nil ? "starts signed out" : "starts with the data you kept" }

    private var notes: String? {
        guard let choice, choice.isSupported, let id = choice.applicationID else { return nil }
        let lines = AppNotes.lines(for: choice.url, applicationID: id)
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private var chosenFirstApp: URL? {
        guard request.isFirst, let requested = request.sourceURL, choice?.isSupported ?? (problem == nil) else { return nil }
        return choice?.url ?? requested
    }

    var body: some View {
        if let firstClone {
            invitation(to: firstClone)
        } else {
            form
        }
    }

    private func invitation(to clone: Clone) -> some View {
        let copy = FirstClonePrompt.dialogCopy(cloneName: clone.name, sourceTitle: clone.sourceTitle, sourceID: clone.sourceID,
                                               mentionsMenuBar: preferences.showsMenuBarItem)
        return ClonelyDialog(
            icon: AppIconStore.shared.icon(for: clone.installedBundle.path), title: copy.title, message: copy.message,
            actions: [
                DialogAction("Later", kind: .quiet, role: .cancel, perform: dismiss),
                DialogAction("Open and sign in", kind: .primary, role: .confirm) {
                    dismiss()
                    state.openProfile(clone)
                },
            ])
    }

    @ViewBuilder
    private var heading: some View {
        if let app = chosenFirstApp {
            HStack(spacing: 16) {
                FileIcon(path: app.path, size: 56)
                title("Clone \(app.deletingPathExtension().lastPathComponent)",
                      detail: "It \(start), with its own settings. The original isn\u{2019}t changed.")
            }
        } else {
            title("New clone", detail: "A second copy of an app, with its own sign-in and settings")
        }
    }

    private func title(_ text: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .heading(.dialog)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(Typeface.body())
                .foregroundStyle(Palette.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var form: some View {
        FormDialog(revealing: problem, result: chosenFirstApp == nil ? choice?.id : nil) {
            VStack(alignment: .leading, spacing: 16) {
                heading
                VStack(alignment: .leading, spacing: 16) {
                    if chosenFirstApp == nil {
                        formField("App") { appPicker }
                        if let choice { verdict(on: choice) }
                    }
                    if let notes { eligibilityNote(notes, glyph: .about, tint: Palette.muted, fill: Palette.surface) }
                    if let problem { eligibilityNote(problem, glyph: .warning, tint: Palette.danger, fill: Palette.dangerSoft).id(FormMark.problem) }
                    if sourceURL != nil {
                        formField("Name") {
                            InputField(prompt: "Claude Work", text: $name, startsFocused: true, onSubmit: submitProfile) {}
                            if !name.isEmpty, !isFinished { NameProblem(name: name) }
                        }
                        .id(FormMark.result)
                        if keptMatch != nil { keptDataChoice }
                        formField("Icon") { IconEditorView(draft: $icon, name: trimmedName, sourceTitle: choice?.name ?? "", appPath: sourceURL?.path, currentPath: nil) }
                    }
                }
                .disabled(state.isProcessing)
            }
        } footer: {
            HStack(spacing: 8) {
                if state.isProcessing {
                    Spinner()
                    Text("Creating\u{2026}").font(Typeface.body()).foregroundStyle(Palette.muted)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(PillButtonStyle(kind: .quiet))
                    .keyboardShortcut(.cancelAction)
                    .disabled(state.isProcessing)
                Button("Create clone", action: submitProfile)
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(state.isProcessing || sourceURL == nil || state.problem(withName: name) != nil || iconChoice == nil)
            }
        }
        .frame(width: 520)
        .dropDestination(for: URL.self) { urls, _ in
            guard let app = urls.first(where: { $0.pathExtension == "app" }) else { return false }
            select(app)
            return true
        }
        .onChange(of: choice) { _ in proposeTitle() }
        .onChange(of: keptMatch) { _ in usesKeptData = false }
        .task {
            kept = state.keptData()
            if state.installedApps.isEmpty { await state.loadSupportedApps() }
            if let app = request.sourceURL { select(app) }
        }
    }

    private var keptDataChoice: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Use the data you kept").font(Typeface.medium()).foregroundStyle(Palette.text)
                Text("From the clone you deleted with this name. It may still be signed in.")
                    .font(Typeface.body(.small)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityHidden(true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { usesKeptData.toggle() }
            Toggle("Use the data you kept", isOn: $usesKeptData).toggleStyle(PillToggleStyle())
        }
    }

    private func formField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Typeface.medium(.small)).foregroundStyle(Palette.muted)
            content()
        }
    }

    @ViewBuilder
    private func verdict(on app: AppSupport) -> some View {
        if let obstacle = app.obstacle {
            eligibilityNote(obstacle, glyph: .warning, tint: Palette.warning, fill: Palette.warningSoft).id(FormMark.result)
        } else {
            let sharesFiles = app.applicationID.map(AppNotes.sharesFiles) ?? true
            eligibilityNote("\(app.name)\(app.version.map { " \($0)" } ?? "") can be cloned. The clone \(start)\(sharesFiles ? " and takes almost no extra space" : ""). The original isn\u{2019}t changed.",
                    glyph: .check, tint: Palette.accent, fill: Palette.accentSoft)
        }
    }

    private func eligibilityNote(_ text: String, glyph: ClonelyGlyph.Name, tint: Color, fill: Color) -> some View {
        CloneMessage(text: text, glyph: glyph, tint: tint, fill: fill)
    }

    private var appPicker: some View {
        VStack(spacing: 8) {
            InputField(prompt: "Search apps", text: $query, startsFocused: request.sourceURL == nil, canBeCleared: true, onSubmit: pickFirst) {
                ClonelyGlyph(name: .search, size: 16)
            }
            ScrollViewReader { scroller in
                appList.onChange(of: choice) { app in
                    if let app, !app.isSupported { scroller.scrollTo(app.id, anchor: .center) }
                }
            }
            .frame(height: 247)
            .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.surface) }
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.border) }
        }
    }

    private var appList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if supported.isEmpty, unsupported.isEmpty, !query.isEmpty {
                    listCaption("No app is called \u{201C}\(query)\u{201D}. Choose Other to look elsewhere.")
                }
                grid {
                    ForEach(supported) { appTile($0) }
                    Button(action: chooseApp) {
                        tile("Other\u{2026}") {
                            ClonelyGlyph(name: .folder, size: 22).foregroundStyle(Palette.faint).frame(width: 40, height: 40)
                        }
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityLabel("Choose another app")
                }
                if !unsupported.isEmpty {
                    listCaption("Can\u{2019}t be cloned. Click one to see why.")
                    grid { ForEach(unsupported) { appTile($0) } }
                }
            }
            .padding(6)
        }
    }

    private func listCaption(_ text: String) -> some View {
        Text(text)
            .font(Typeface.body(.caption))
            .foregroundStyle(Palette.faint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.top, 8)
    }

    private func grid<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        TileGrid(columns: .fixed(5)) { content() }
    }

    private func appTile(_ app: AppSupport) -> some View {
        Button { pick(app) } label: {
            tile(app.name) { FileIcon(path: app.url.path, size: 40) }
                .opacity(app.isSupported || choice == app ? 1 : 0.45)
        }
        .buttonStyle(TileButtonStyle(isSelected: choice == app))
        .help(app.name)
        .accessibilityLabel(app.isSupported ? app.name : "\(app.name), can\u{2019}t be cloned")
        .accessibilityAddTraits(choice == app ? .isSelected : [])
    }

    private func tile<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 4) {
            icon()
            Text(title)
                .font(Typeface.body(.caption))
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }

    private func select(_ url: URL) {
        let app = url.standardizedFileURL
        if let listed = (state.installedApps + extraApps).first(where: { $0.url.path == app.path }) {
            pick(listed)
        } else if let found = AppSupport(app) {
            extraApps.append(found)
            pick(found)
        } else {
            choice = nil
            let isClonely = Bundle(url: app)?.bundleIdentifier == Bundle.main.bundleIdentifier
            problem = isClonely ? "Clonely can\u{2019}t clone itself. Choose another app."
                : "This is already a clone. Choose the original app instead."
        }
    }

    private func pickFirst() {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty, let app = supported.first ?? unsupported.first else { return }
        pick(app)
    }

    private func pick(_ app: AppSupport) {
        problem = nil
        choice = app
    }

    private func proposeTitle() {
        guard let sourceURL, trimmedName.isEmpty || name == proposedTitle else { return }
        proposedTitle = CloneNaming.suggestion(
            sourceTitle: sourceURL.deletingPathExtension().lastPathComponent, existing: state.clones.map(\.name))
        name = proposedTitle
    }

    private func chooseApp() {
        let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if let chosen = CloneFilePicker.select(types: [.applicationBundle], directory: applications) { select(chosen) }
    }

    private func submitProfile() {
        guard !state.isProcessing, state.problem(withName: name) == nil, let sourceURL, let choice = iconChoice else { return }
        problem = nil
        isFinished = true
        let reused = reusedData
        Task {
            problem = await state.saveProfile(name: trimmedName, sourceURL: sourceURL, icon: choice, reusing: reused)
            isFinished = problem == nil
            if isFinished { finish(invites: reused == nil) }
        }
    }

    private func finish(invites: Bool) {
        if invites, request.isFirst, !preferences.opensAfterCreating, let created = state.selectedClone {
            firstClone = created
        } else {
            dismiss()
        }
    }
}

@MainActor
enum CloneFilePicker {
    static func select(types: [UTType], directory: URL? = nil) -> URL? {
        let browser = NSOpenPanel()
        browser.directoryURL = directory
        browser.allowedContentTypes = types
        browser.allowsMultipleSelection = false
        return browser.runModal() == .OK ? browser.url : nil
    }
}

struct CloneMessage: View {
    let text: String
    var glyph: ClonelyGlyph.Name = .warning
    var tint: Color = Palette.danger
    var fill: Color = Palette.dangerSoft
    var ink: Color = Palette.text

    var body: some View {
        Label {
            Text(text).font(Typeface.body(.small)).foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            ClonelyGlyph(name: glyph, size: 18).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(fill, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}
