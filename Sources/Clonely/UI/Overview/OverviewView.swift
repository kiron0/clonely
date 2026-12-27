import ClonelyKit
import ClonelyUI
import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var state: MainViewModel

    private var running: [Clone] { state.clones.filter { state.running.contains($0.profileKey) } }

    private var shortlist: [Clone] {
        let idle = state.clones.filter { !state.running.contains($0.profileKey) }
        let chosen = Set((running + idle).prefix(8).map(\.profileKey))
        return state.clones.filter { chosen.contains($0.profileKey) }
    }

    private var unusedApps: [URL] {
        let used = Set(state.clones.map(\.sourcePath))
        return state.supportedApps.filter { !used.contains($0.path) }
    }

    var body: some View {
        PageHeader(title: "Overview", subtitle: "Open any clone of your apps, each with its own sign-in") {
            NewCloneButton()
        }
        if !running.isEmpty { runningNow }
        launcher
        if !unusedApps.isEmpty { suggestions }
    }

    private var launcher: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Open a clone") {
                if state.clones.count > shortlist.count {
                    Button("See all \(state.clones.count)") { state.open(.library(.all)) }
                        .buttonStyle(PillButtonStyle(kind: .quiet, isCompact: true))
                        .padding(.trailing, -12)
                }
            }
            TileGrid(columns: .adaptive(minimum: 98, maximum: 150), spacing: 8) {
                ForEach(shortlist) { LaunchTile(clone: $0) }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private var runningNow: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Running now") {
                Text(running.count == 1 ? "1 open" : "\(running.count) open")
                    .font(Typeface.data())
                    .foregroundStyle(Palette.faint)
            }
            TileGrid(columns: .adaptive(minimum: 290), spacing: 12) {
                ForEach(running) { RunningTile(clone: $0) }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Clone another app") {}
            Text("These apps on your Mac also work with Clonely")
                .font(Typeface.body())
                .foregroundStyle(Palette.muted)
                .padding(.top, -8)
            AppChips(apps: unusedApps)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct NewCloneButton: View {
    @EnvironmentObject private var state: MainViewModel
    @Environment(\.contentWidth) private var contentWidth

    var body: some View {
        if state.isProcessing { ProgressView().controlSize(.small).accessibilityLabel("Working") }
        Button { state.requestNewClone() } label: {
            if contentWidth < Breakpoint.iconOnlyActions {
                ClonelyGlyph(name: .plus, size: 16)
            } else {
                Label { Text("New clone") } icon: { ClonelyGlyph(name: .plus, size: 16) }
            }
        }
            .buttonStyle(PillButtonStyle(kind: .primary))
            .accessibilityLabel("New clone")
            .help("New clone")
            .disabled(state.isProcessing)
    }
}

private struct RunningTile: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone
    @State private var isQuitting = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Corner.control, style: .continuous)
        HStack(spacing: 8) {
            Button { state.openProfile(clone) } label: {
                HStack(spacing: 12) {
                    FileIcon(path: clone.installedBundle.path, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clone.name)
                            .font(Typeface.strong())
                            .foregroundStyle(Palette.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Circle().fill(Palette.accent).frame(width: 6, height: 6)
                            Text(state.formattedSize(of: clone)).font(Typeface.data(.caption))
                        }
                        .foregroundStyle(Palette.faint)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
            }
            .buttonStyle(RowButtonStyle())
            .help("Show \(clone.name)")
            .accessibilityLabel("Show \(clone.name)")
            Button(isQuitting ? "Quitting\u{2026}" : "Quit", action: requestExit)
                .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                .disabled(isQuitting)
                .accessibilityLabel("Quit \(clone.name)")
        }
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: 66)
        .rowHighlight(in: Corner.control, inset: 0)
        .background { shape.fill(Palette.surface) }
        .overlay { shape.strokeBorder(Palette.border) }
        .contextMenu { CloneActions(clone: clone) }
    }

    private func requestExit() {
        isQuitting = true
        Task {
            await state.closeProfile(clone)
            isQuitting = false
        }
    }
}

private struct LaunchTile: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone

    private var isOpen: Bool { state.running.contains(clone.profileKey) }

    var body: some View {
        Button { state.openProfile(clone) } label: {
            VStack(spacing: 8) {
                FileIcon(path: clone.installedBundle.path, size: 56)
                Text(clone.name)
                    .font(Typeface.medium(.small))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .truncationMode(.middle)
                if isOpen {
                    Badge(text: "Running", tone: .live)
                } else if state.damaged.contains(clone.profileKey) {
                    Badge(text: "Needs repair", tone: .notice)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(TileButtonStyle())
        .contextMenu { CloneActions(clone: clone) }
        .help(isOpen ? "Show \(clone.name)" : "Open \(clone.name)")
        .accessibilityLabel(isOpen ? "Show \(clone.name)" : "Open \(clone.name)")
        .accessibilityValue(isOpen ? "Running" : "Not running")
        .accessibilityAction(named: "Details") { state.open(.clone(clone.profileKey)) }
    }
}

private struct AppChips: View {
    @EnvironmentObject private var state: MainViewModel
    let apps: [URL]

    var body: some View {
        FlowLayout {
            ForEach(apps, id: \.self) { app in
                let name = app.deletingPathExtension().lastPathComponent
                Button { state.requestNewClone(from: app) } label: {
                    HStack(spacing: 8) {
                        FileIcon(path: app.path, size: 18)
                        Text(name)
                        ClonelyGlyph(name: .plus, size: 12)
                    }
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .accessibilityLabel("New clone of \(name)")
            }
        }
        .disabled(state.isProcessing)
    }
}
