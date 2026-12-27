import ClonelyKit
import ClonelyUI
import SwiftUI

struct MainWindowView: View {
    @EnvironmentObject private var state: MainViewModel
    @State private var isDropTargeted = false
    @EnvironmentObject private var preferences: ConfigStore
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion

    static let minimumSize = CGSize(width: 560, height: 480)

    var body: some View {
        GeometryReader { geometry in
            let isRail = geometry.size.width < Breakpoint.sidebarRail
            let sidebar: CGFloat = isRail ? 72 : 250
            let margin: CGFloat = isRail ? 16 : 24
            let available = geometry.size.width - sidebar - margin - (isRail ? 6 : 14)
            if state.showsWelcome {
                WelcomeView()
            } else {
                HStack(spacing: 0) {
                    SidebarView(isRail: isRail).frame(width: sidebar)
                    pageContent(leading: isRail ? 6 : 14, trailing: margin)
                        .environment(\.contentWidth, min(1040, available))
                }
                .animation(systemReducesMotion || preferences.reducesMotion ? nil : .easeOut(duration: 0.2), value: isRail)
            }
        }
        .disabled(state.hasDialog)
        .environment(\.isBehindDialog, state.hasDialog)
        .accessibilityHidden(state.hasDialog)
        .background { CanvasBackground(pattern: preferences.canvas) }
        .overlay { dropHighlight }
        .overlay { DialogsView() }
        .environment(\.prefersStillness, preferences.reducesMotion)
        .ignoresSafeArea()
        .tint(Palette.accent)
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .dropDestination(for: URL.self) { urls, _ in
            guard !state.hasDialog else { return false }
            if let backup = urls.first(where: { $0.pathExtension == CloneBackup.fileExtension }) {
                state.requestRestore(from: backup)
                return true
            }
            guard let app = urls.first(where: { $0.pathExtension == "app" }) else { return false }
            state.requestNewClone(from: app)
            return true
        } isTargeted: { isDropTargeted = $0 && !state.hasDialog }
        .task { await state.loadSupportedApps() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.reloadLibrary()
            Task { await state.loadSupportedApps() }
        }
    }

    private func pageContent(leading: CGFloat, trailing: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                UpdateBannerView()
                switch state.page {
                case .overview: OverviewView()
                case .library(let filter): CloneListView(filter: filter).id(filter)
                case .clone:
                    if let clone = state.selectedClone {
                        CloneDetailsView(clone: clone).id("\(clone.profileKey)-\(state.savedEdits)")
                    }
                case .settings(let tab): SettingsView(tab: tab)
                }
            }
            .frame(maxWidth: 1040, alignment: .topLeading)
            .padding(.leading, leading)
            .padding(.trailing, trailing)
            .padding(.top, 40)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(state.page)
    }

    @ViewBuilder
    private var dropHighlight: some View {
        if isDropTargeted {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Palette.accent, lineWidth: 3)
                .padding(8)
                .allowsHitTesting(false)
        }
    }
}
