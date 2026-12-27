import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct MainPopoverView: View {
    static let width: CGFloat = 372
    private static let maximumHeight: CGFloat = 640
    private static let headerHeight: CGFloat = 62
    private static let footerHeight: CGFloat = 57

    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore
    @State private var query = ""
    let close: () -> Void
    let showWindow: () -> Void

    private var visible: [Clone] { state.visibleClones(in: .all, matching: query) }

    private var summary: String {
        if state.clones.isEmpty { return "No clones yet" }
        let total = state.clones.count == 1 ? "1 clone" : "\(state.clones.count) clones"
        return state.running.isEmpty ? total : "\(total), \(state.running.count) running"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if showsSearch {
                InputField(prompt: "Search clones", text: $query, startsFocused: true, canBeCleared: true, onSubmit: openFirst) {
                    ClonelyGlyph(name: .search, size: 16)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            if state.clones.isEmpty {
                empty
            } else {
                list
            }
            footer
        }
        .frame(width: Self.width)
        .frame(maxHeight: heightLimit)
        .fixedSize(horizontal: false, vertical: true)
        .background { CanvasBackground(pattern: preferences.canvas) }
        .environment(\.prefersStillness, preferences.reducesMotion)
        .tint(Palette.accent)
    }

    private var showsSearch: Bool { state.clones.count > 6 }

    private var heightLimit: CGFloat {
        let available = (NSScreen.main?.visibleFrame.height ?? .infinity) - 24
        return min(Self.maximumHeight, available)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image("Logo").resizable().frame(width: 38, height: 38).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Clonely").heading(.title)
                Text(summary).font(Typeface.body(.caption)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Button { leave { state.requestNewClone() } } label: { ClonelyGlyph(name: .plus, size: 16) }
                .buttonStyle(RoundButtonStyle())
                .disabled(state.isProcessing)
                .help("New clone")
                .accessibilityLabel("New clone")
            MenuButton(title: "Settings and help", style: RoundButtonStyle(), entries: helpMenu) {
                ClonelyGlyph(name: .more, size: 16)
            }
            .help("Settings and help")
        }
        .padding(.horizontal, 16)
        .frame(height: Self.headerHeight)
    }

    private func helpMenu() -> [MenuEntry] {
        let topics = HelpTopic.allCases.map { topic in
            MenuEntry.action(topic.menuTitle) {
                if topic.opensWindow { leave {} }
                topic.open(in: state)
            }
        }
        return [.action("Settings\u{2026}") { leave { state.open(.settings(.general)) } }, .divider] + topics
            + [.divider, .action("About Clonely") { leave { state.open(.settings(.about)) } }]
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if visible.isEmpty {
                    Text("No clone or app is called \u{201C}\(query)\u{201D}.")
                        .font(Typeface.body(.small))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 12)
                }
                ForEach(SourceApp.groupedSources(from: visible)) { app in
                    appGroup(app, visible.filter { $0.sourceID == app.applicationID })
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func appGroup(_ app: SourceApp, _ clones: [Clone]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FileIcon(path: app.path, size: 18)
                Text(app.name).font(Typeface.strong(.small)).foregroundStyle(Palette.text).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if SourceApp.groupedSources(from: visible).count > 1 {
                    Text(clones.count == 1 ? "1 clone" : "\(clones.count) clones")
                        .font(Typeface.body(.caption)).foregroundStyle(Palette.faint)
                }
            }
            .frame(height: 20)
            .padding(.horizontal, 6)
            VStack(spacing: 0) {
                ForEach(clones) { clone in
                    PanelRow(clone: clone, open: {
                        state.openProfile(clone)
                        close()
                    }, showWindow: { leave {} })
                    Rectangle().fill(Palette.border).frame(height: 1).padding(.leading, 58)
                }
                Button {
                    leave { state.requestNewClone(from: URL(fileURLWithPath: app.path)) }
                } label: {
                    HStack(spacing: 12) {
                        ClonelyGlyph(name: .plus, size: 12)
                            .frame(width: 28, height: 28)
                            .overlay {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])).opacity(0.6)
                            }
                            .frame(width: 34)
                        Text("New clone of \(app.name)").font(Typeface.medium(.small)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowButtonStyle())
                .rowHighlight()
                .disabled(state.isProcessing)
            }
            .card()
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Text("Make a clone of an app with its own sign-in, then open it from here.")
                .font(Typeface.body(.small))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { leave { state.requestNewClone() } } label: {
                Label { Text("New clone") } icon: { ClonelyGlyph(name: .plus, size: 16) }
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button { leave {} } label: {
                HStack(spacing: 8) {
                    ClonelyGlyph(name: .overview, size: 16).foregroundStyle(Palette.accent)
                    Text("Open Clonely")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(FooterButtonStyle())
            Button { NSApp.terminate(nil) } label: {
                HStack(spacing: 6) {
                    ClonelyGlyph(name: .power, size: 14)
                    Text("Quit")
                }
            }
            .buttonStyle(FooterButtonStyle(isDanger: true))
            .help("Quit Clonely. Open clones stay open.")
            .accessibilityLabel("Quit Clonely")
        }
        .padding(.horizontal, 12)
        .frame(height: Self.footerHeight)
        .background { Palette.card }
        .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
    }

    private func openFirst() {
        guard let first = visible.first else { return }
        state.openProfile(first)
        close()
    }

    private func leave(for action: () -> Void) {
        close()
        showWindow()
        action()
    }
}

private struct PanelRow: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone
    let open: () -> Void
    let showWindow: () -> Void

    private var isOpen: Bool { state.running.contains(clone.profileKey) }

    private var detail: String {
        if isOpen { return "Running" }
        if state.damaged.contains(clone.profileKey) { return "Needs repair" }
        return state.formattedSize(of: clone)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 12) {
                    FileIcon(path: clone.installedBundle.path, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(clone.name).font(Typeface.medium(.body)).foregroundStyle(Palette.text)
                            .lineLimit(1).truncationMode(.middle)
                        HStack(spacing: 4) {
                            if isOpen { Circle().fill(Palette.accent).frame(width: 6, height: 6) }
                            Text(detail).font(Typeface.body(.caption))
                                .foregroundStyle(isOpen ? Palette.accent : state.damaged.contains(clone.profileKey) ? Palette.warning : Palette.faint)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12)
                .frame(height: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowButtonStyle())
            .help(isOpen ? "Show \(clone.name)" : "Open \(clone.name)")
            .accessibilityLabel("\(isOpen ? "Show" : "Open") \(clone.name), \(detail)")
            if isOpen {
                Button("Quit") { Task { await state.closeProfile(clone) } }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .accessibilityLabel("Quit \(clone.name)")
                    .padding(.trailing, 12)
            }
        }
        .rowHighlight()
        .clickMenu(clone.name) { state.menu(for: clone, showWindow: showWindow) }
    }
}

private struct FooterButtonStyle: ButtonStyle {
    var isDanger = false
    @State private var isHovered = false

    private var foreground: Color {
        guard isDanger else { return Palette.text }
        return isHovered ? Palette.danger : Palette.muted
    }

    private var border: Color {
        guard isHovered else { return Palette.border }
        return isDanger ? Palette.danger.opacity(0.4) : Palette.borderStrong
    }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .font(Typeface.medium(.small))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background { shape.fill(isHovered ? (isDanger ? Palette.dangerSoft : Palette.hover) : Palette.surface) }
            .overlay { shape.strokeBorder(border) }
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .onHover { isHovered = $0 }
    }
}

private struct RoundButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? Palette.text : Palette.muted)
            .frame(width: 32, height: 32)
            .background { Circle().fill(isHovered ? Palette.hover : Palette.surface) }
            .overlay { Circle().strokeBorder(Palette.border) }
            .contentShape(Circle())
            .contentShape(.focusEffect, Circle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { isHovered = $0 }
    }
}
