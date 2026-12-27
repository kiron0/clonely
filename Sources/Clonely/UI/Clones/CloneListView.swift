import ClonelyKit
import ClonelyUI
import SwiftUI

private enum CloneOrder: String, CaseIterable {
    case name = "Name"
    case size = "Data size"
}

struct CloneListView: View {
    @EnvironmentObject private var state: MainViewModel
    @Environment(\.contentWidth) private var contentWidth
    let filter: SidebarFilter
    @State private var query = ""
    @AppStorage("library.order") private var order: CloneOrder = .name

    private var visible: [Clone] { state.visibleClones(in: filter, matching: query) }

    private var title: String {
        switch filter {
        case .all: return "Clones"
        case .running: return "Running"
        case .app(let applicationID): return state.clones.first { $0.sourceID == applicationID }?.sourceTitle ?? "Clones"
        }
    }

    private var subtitle: String {
        switch filter {
        case .all: return "Every clone, grouped by the app it came from"
        case .running: return "Clones that are open right now"
        case .app: return "Each clone keeps its own sign-in and settings"
        }
    }

    var body: some View {
        PageHeader(title: title, subtitle: subtitle) { NewCloneButton() }
        HStack(spacing: 8) {
            InputField(prompt: "Search clones", text: $query, canBeCleared: true) {
                ClonelyGlyph(name: .search, size: 16)
            }
            .frame(maxWidth: contentWidth < Breakpoint.singleColumn ? .infinity : 280)
            Spacer(minLength: 0)
            Menu {
                Picker("Sort by", selection: $order) {
                    ForEach(CloneOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label {
                    if contentWidth >= Breakpoint.iconOnlyActions { Text("Sort by \(order.rawValue.lowercased())") }
                } icon: {
                    ClonelyGlyph(name: .sort, size: 16)
                }
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(PillButtonStyle(kind: .secondary))
            .fixedSize()
            .accessibilityLabel("Sort by \(order.rawValue.lowercased())")
        }
        if visible.isEmpty {
            emptyMessage
        } else {
            ForEach(SourceApp.groupedSources(from: visible)) { app in
                AppCard(app: app, clones: sorted(visible.filter { $0.sourceID == app.applicationID }))
            }
        }
    }

    private func sorted(_ clones: [Clone]) -> [Clone] {
        guard order == .size else { return clones }
        return clones.sorted { (state.storageBytes[$0.profileKey] ?? 0) > (state.storageBytes[$1.profileKey] ?? 0) }
    }

    private var emptyMessage: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(query.isEmpty ? (filter == .running ? "Nothing is open" : "No clones yet") : "No matches")
                .font(Typeface.strong(.title))
                .foregroundStyle(Palette.text)
            Text(query.isEmpty
                 ? (filter == .running ? "Open a clone and it appears here." : "Create one to run an app under a second account.")
                 : "No clone or app is called \u{201C}\(query)\u{201D}.")
                .font(Typeface.body())
                .foregroundStyle(Palette.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

private struct AppCard: View {
    @EnvironmentObject private var state: MainViewModel
    let app: SourceApp
    let clones: [Clone]

    private var detail: String {
        "\(clones.count == 1 ? "1 clone" : "\(clones.count) clones"), \(state.formattedSize(of: clones))"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                FileIcon(path: app.path, size: 28).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).heading(.title).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Text(detail).font(Typeface.body(.caption)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { state.requestNewClone(from: URL(fileURLWithPath: app.path)) } label: {
                    Label { Text("Add") } icon: { ClonelyGlyph(name: .plus, size: 16) }
                }
                .buttonStyle(PillButtonStyle(kind: .quiet, isCompact: true))
                .disabled(state.isProcessing)
                .accessibilityLabel("New clone of \(app.name)")
                .padding(.trailing, -4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Rectangle().fill(Palette.border).frame(height: 1)
            VStack(spacing: 2) {
                ForEach(clones) { CloneRow(clone: $0) }
            }
            .padding(8)
        }
        .card()
    }
}

private struct CloneRow: View {
    @EnvironmentObject private var state: MainViewModel
    let clone: Clone

    private var isOpen: Bool { state.running.contains(clone.profileKey) }

    var body: some View {
        HStack(spacing: 8) {
            Button { state.open(.clone(clone.profileKey)) } label: {
                HStack(spacing: 12) {
                    FileIcon(path: clone.installedBundle.path, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(clone.name)
                                .font(Typeface.medium(.body))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if isOpen { Badge(text: "Running", tone: .live) }
                            if state.damaged.contains(clone.profileKey) { Badge(text: "Needs repair", tone: .notice) }
                            if state.shouldRecreate(clone) { Badge(text: "Updates when opened", tone: .notice) }
                        }
                        Text(state.formattedSize(of: clone)).font(Typeface.data(.caption)).foregroundStyle(Palette.faint)
                    }
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .buttonStyle(RowButtonStyle())
            .help("Details for \(clone.name)")
            .accessibilityLabel("\(clone.name), \(isOpen ? "running" : "not running")")
            .accessibilityHint("Shows details")
            Button(isOpen ? "Show" : "Open") { state.openProfile(clone) }
                .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                .accessibilityLabel("\(isOpen ? "Show" : "Open") \(clone.name)")
                .padding(.trailing, 8)
        }
        .rowHighlight(in: Corner.card - 8, inset: 0)
        .contextMenu { CloneActions(clone: clone) }
    }
}
