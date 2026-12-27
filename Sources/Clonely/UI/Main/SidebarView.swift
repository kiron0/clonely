import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var state: MainViewModel
    let isRail: Bool

    private var apps: [SourceApp] { SourceApp.groupedSources(from: state.clones) }

    private var highlighted: Page {
        if case .clone = state.page { return state.returnPage }
        return state.page
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image("Logo")
                    .resizable()
                    .frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                if !isRail {
                    Text("Clonely")
                        .heading(.dialog)
                        .fixedSize()
                }
            }
            .frame(maxWidth: isRail ? .infinity : nil)
            .padding(.leading, isRail ? 0 : 8)
            .padding(.bottom, 16)

            if isInSettings {
                settingsList
            } else {
                pages
                navigationItem("Settings", .settings(.general)) { glyph(.settings, .settings(.general)) }
            }
            if !state.clones.isEmpty, !isRail { StorageSummary(apps: apps).padding(.top, 12) }
        }
        .padding(.leading, isRail ? 12 : 16)
        .padding(.trailing, isRail ? 10 : 12)
        .padding(.top, 44)
        .padding(.bottom, 16)
    }

    private var isInSettings: Bool {
        if case .settings = state.page { return true }
        return false
    }

    private var settingsList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                Button { state.goBack() } label: { rowLabel("Back to app", 0, ClonelyGlyph(name: .back).foregroundStyle(Palette.iconIdle)) }
                    .buttonStyle(NavigationRowStyle(isSelected: false))
                    .keyboardShortcut("[")
                    .help("Back to app")
                heading("Settings")
                ForEach(SettingsTab.allCases) { tab in
                    navigationItem(tab.title, .settings(tab)) { glyph(tab.glyph, .settings(tab)) }
                }
            }
            .padding(.bottom, 12)
        }
    }

    private var pages: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                navigationItem("Overview", .overview) { glyph(.overview, .overview) }
                navigationItem("Clones", .library(.all), count: state.clones.count) { glyph(.clones, .library(.all)) }
                navigationItem("Running", .library(.running), count: state.running.count) { glyph(.running, .library(.running)) }
                if !apps.isEmpty {
                    heading("Apps")
                    ForEach(apps) { app in
                        navigationItem(app.name, .library(.app(app.applicationID)), count: app.cloneCount) {
                            FileIcon(path: app.path, size: 20)
                        }
                        .clickMenu(app.name) {
                            [.action("New clone of \(app.name)\u{2026}", isEnabled: !state.isProcessing) {
                                state.requestNewClone(from: URL(fileURLWithPath: app.path))
                            }]
                        }
                    }
                }
            }
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func heading(_ title: String) -> some View {
        if isRail {
            Capsule().fill(Palette.borderStrong).frame(width: 20, height: 1.5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .accessibilityHidden(true)
        } else {
            Text(title)
                .font(Typeface.medium(.small))
                .foregroundStyle(Palette.faint)
                .padding(.leading, 12)
                .padding(.top, 24)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func glyph(_ name: ClonelyGlyph.Name, _ page: Page) -> some View {
        ClonelyGlyph(name: name, isActive: highlighted == page)
    }

    private func navigationItem<Icon: View>(_ title: String, _ page: Page, count: Int = 0,
                                 @ViewBuilder icon: () -> Icon) -> some View {
        Button { state.open(page) } label: {
            rowLabel(title, count, icon().foregroundStyle(highlighted == page ? Palette.accent : Palette.iconIdle))
        }
        .buttonStyle(NavigationRowStyle(isSelected: highlighted == page))
        .help(title)
        .accessibilityLabel(count > 0 ? "\(title), \(count)" : title)
        .accessibilityAddTraits(highlighted == page ? .isSelected : [])
    }

    private func rowLabel<Icon: View>(_ title: String, _ count: Int, _ icon: Icon) -> some View {
        HStack(spacing: 12) {
            icon.frame(width: 20)
            if !isRail {
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if count > 0 { Text("\(count)").font(Typeface.data()).foregroundStyle(Palette.faint) }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct NavigationRowStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .font(isSelected ? Typeface.medium() : Typeface.body())
            .foregroundStyle(isSelected || isHovered ? Palette.text : Palette.muted)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background {
                if isSelected {
                    shape.fill(Palette.surface).shadow(color: Palette.shadow, radius: 1, y: 1)
                } else if isHovered {
                    shape.fill(Palette.surface.opacity(0.5))
                }
            }
            .overlay { if isSelected { shape.strokeBorder(Palette.border) } }
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
            .onHover { isHovered = $0 }
    }
}

private struct StorageSummary: View {
    @EnvironmentObject private var state: MainViewModel
    let apps: [SourceApp]

    private var summary: String {
        let clones = state.clones.count == 1 ? "1 clone" : "\(state.clones.count) clones"
        return "\(clones) of \(apps.count == 1 ? "1 app" : "\(apps.count) apps")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Your data").font(Typeface.strong(.small)).foregroundStyle(Palette.text)
                Spacer()
                Text(state.formattedSize(of: state.clones)).font(Typeface.data()).foregroundStyle(Palette.faint)
            }
            Text(summary).font(Typeface.body(.caption)).foregroundStyle(Palette.muted)
        }
        .padding(16)
        .card()
        .accessibilityElement(children: .combine)
    }
}
