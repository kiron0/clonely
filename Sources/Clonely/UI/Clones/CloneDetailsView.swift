import ClonelyKit
import ClonelyUI
import SwiftUI

struct CloneDetailsView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore
    @Environment(\.contentWidth) private var contentWidth
    let clone: Clone
    @State private var name: String
    @State private var icon = IconDraft(mode: .retainImage)
    @State private var limits: [String] = []

    init(clone: Clone) {
        self.clone = clone
        _name = State(initialValue: clone.name)
    }

    private var isDamaged: Bool { state.damaged.contains(clone.profileKey) }
    private var isOpen: Bool { state.running.contains(clone.profileKey) }
    private var isDiscord: Bool { clone.sourceID == DiscordLauncher.bundleID }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var iconChoice: ArtworkChoice? { icon.choice(for: trimmedName, of: clone.sourceTitle) }
    private var hasChanges: Bool { trimmedName != clone.name || icon.mode != .retainImage }

    var body: some View {
        Button { state.goBack() } label: { Label { Text("Back") } icon: { ClonelyGlyph(name: .back, size: 16) } }
            .buttonStyle(PillButtonStyle(kind: .quiet, isCompact: true))
            .keyboardShortcut("[")
            .padding(.leading, -12)
            .padding(.bottom, -6)
        header
        columns {
            appearanceCard
            VStack(spacing: 16) {
                storageCard
                if !limits.isEmpty { limitsCard }
                if !clone.linkSchemes.isEmpty { linksCard }
                manageCard
            }
            .frame(maxWidth: isStacked ? .infinity : contentWidth < 760 ? 256 : 300)
        }
        .onChange(of: clone) { _ in revert() }
        .task(id: clone.sourcePath) { limits = await readLimits() }
    }

    private var isStacked: Bool { contentWidth < Breakpoint.singleColumn }

    @ViewBuilder
    private func columns<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if isStacked {
            VStack(spacing: 16, content: content)
        } else {
            HStack(alignment: .top, spacing: 16, content: content)
        }
    }

    @ViewBuilder
    private var header: some View {
        if isStacked {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) { identity }
                actions
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else {
            HStack(spacing: 16) {
                identity
                Spacer(minLength: 8)
                actions
            }
            .padding(20)
            .card()
        }
    }

    @ViewBuilder
    private var identity: some View {
        IconPreview(draft: icon, letter: icon.letter(for: trimmedName, of: clone.sourceTitle), appPath: clone.sourcePath, currentPath: clone.installedBundle.path,
                    size: isStacked ? 60 : 84)
        VStack(alignment: .leading, spacing: 6) {
            Text(clone.name)
                .heading(isStacked ? .dialog : .page)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Text(origin).font(Typeface.body()).foregroundStyle(Palette.muted).lineLimit(1)
                if isOpen { Badge(text: "Running", tone: .live) }
            }
            if let note {
                Text(note).font(Typeface.body(.small)).foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if isOpen {
                Button("Quit") { Task { await state.closeProfile(clone) } }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
            }
            Button(isOpen ? "Show" : isDamaged ? "Repair and open" : "Open") { state.openProfile(clone) }
                .buttonStyle(PillButtonStyle(kind: .primary))
        }
        .disabled(state.isProcessing)
    }

    private var origin: String {
        guard let version = clone.copiedRelease?.split(separator: " ").first else { return "Clone of \(clone.sourceTitle)" }
        return "Clone of \(clone.sourceTitle) \(version)"
    }

    private var note: String? {
        if isDamaged { return "Something changed inside this clone, so macOS would refuse to open it. Clonely can repair it. Its data stays as it is." }
        if state.shouldRecreate(clone) {
            return isDiscord
                ? "Discord\u{2019}s launcher was updated. This clone gets it the next time it opens. Discord updates the rest itself."
                : "\(clone.sourceTitle) was updated. This clone updates the next time it opens."
        }
        if state.hasOlderSource(clone) { return "The original app is older than this clone." }
        return nil
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Name and icon") {}
            InputField(prompt: "Name", text: $name, onSubmit: save) {}
            NameProblem(name: name, current: clone.name)
            IconEditorView(draft: $icon, name: trimmedName, sourceTitle: clone.sourceTitle, appPath: clone.sourcePath, currentPath: clone.installedBundle.path)
            if isDiscord {
                Text("While this clone is open, the Dock may show Discord\u{2019}s own name and icon.")
                    .font(Typeface.body(.small)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.isIconOutdated(clone), icon.mode == .retainImage {
                HStack(spacing: 12) {
                    Text("Your Mac\u{2019}s icon style changed after this badge was drawn.")
                        .font(Typeface.body(.small)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Redraw") {
                        Task { await state.save(CloneEdit(clone: clone, name: clone.name, icon: .reuseArtwork)) }
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .disabled(state.isProcessing)
                }
            }
            HStack(spacing: 8) {
                Button("Save changes", action: save)
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .disabled(!hasChanges || state.isProcessing || state.problem(withName: name, current: clone.name) != nil || iconChoice == nil)
                if hasChanges {
                    Button("Revert", action: revert).buttonStyle(PillButtonStyle(kind: .quiet))
                }
                if state.isProcessing { Spinner() }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Data") {
                Text(state.formattedSize(of: clone)).font(Typeface.data(.small)).foregroundStyle(Palette.muted)
            }
            Text("Its sign-in, settings and history")
                .font(Typeface.body(.small))
                .foregroundStyle(Palette.muted)
            FlowLayout {
                Button("Show data") { state.showProfileInFinder(clone) }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                Button("Show app") { state.revealApp(clone) }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Limits") {}
            ForEach(limits, id: \.self) { limit in
                Text(limit)
                    .font(Typeface.body(.small))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func readLimits() async -> [String] {
        let app = URL(fileURLWithPath: clone.sourcePath), id = clone.sourceID
        return await Task.detached { AppNotes.limits(for: app, applicationID: id) }.value
    }

    private var linksCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Sign-in links") {}
            Text(preferences.routesLinks
                 ? "Links go to the clone or original you used last, so finish a sign-in before you switch. Choose where the next one opens."
                 : "Automatic switching is off. Choose which app opens sign-in links.")
                .font(Typeface.body(.small))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout {
                Button("This clone") { state.assignLinks(to: clone) }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                Button("Original app") { state.restoreSourceLinks(clone) }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var manageCard: some View {
        VStack(spacing: 0) {
            manageRow("Duplicate this clone", "Duplicate\u{2026}") { state.requestDuplicate(clone) }
            Rectangle().fill(Palette.border).frame(height: 1)
            manageRow("Back up (optional)", "Back up\u{2026}") { state.requestBackup(clone) }
            Rectangle().fill(Palette.border).frame(height: 1)
            manageRow("Remove this clone", "Delete\u{2026}", kind: .danger) { state.requestDelete(clone) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .card()
    }

    private func manageRow(_ title: String, _ button: String, kind: PillButtonStyle.Kind = .secondary,
                           action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(Typeface.body(.small)).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(button, action: action)
                .buttonStyle(PillButtonStyle(kind: kind, isCompact: true))
                .disabled(state.isProcessing)
        }
        .frame(minHeight: 48)
    }

    private func revert() {
        name = clone.name
        icon = IconDraft(mode: .retainImage)
    }

    private func save() {
        guard hasChanges, state.problem(withName: name, current: clone.name) == nil, let choice = iconChoice else { return }
        Task { await state.save(CloneEdit(clone: clone, name: trimmedName, icon: choice)) }
    }
}
