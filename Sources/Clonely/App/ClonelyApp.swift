import ClonelyKit
import ClonelyUI
import SwiftUI

@main
struct ClonelyApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(ClonelyLifecycle.self) var lifecycle
    @StateObject private var state = MainViewModel.shared
    @StateObject private var releaseMonitor = ClonelyApp.releaseMonitor
    @StateObject private var updateSession = ClonelyApp.updateSession

    static let releaseMonitor = ReleaseMonitor(
        provider: GitHubReleases(endpoint: ClonelyConfig.latestReleaseURL),
        installed: ClonelyConfig.releaseNumber)
    static let updateInstaller = UpdateInstaller(replacing: Bundle.main.bundleURL)
    static let updateSession = UpdateSession(installer: updateInstaller)

    init() { Typeface.register(from: Bundle.main.resourceURL?.appendingPathComponent("Fonts")) }

    var body: some Scene {
        Window("Clonely", id: Self.mainWindowID) {
            MainWindowView()
                .environmentObject(state)
                .environmentObject(releaseMonitor)
                .environmentObject(updateSession)
                .environmentObject(ConfigStore.shared)
                .modifier(MainWindowOpener(lifecycle: lifecycle))
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Clonely") {
                    lifecycle.showMainWindow()
                    state.open(.settings(.about))
                }
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates\u{2026}") {
                    lifecycle.showMainWindow()
                    state.checkForUpdates(with: releaseMonitor)
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Clone\u{2026}") {
                    lifecycle.showMainWindow()
                    state.requestNewClone()
                }
                    .keyboardShortcut("n")
                    .disabled(state.isProcessing)
                Button("Restore Backup\u{2026}") {
                    lifecycle.showMainWindow()
                    state.requestRestore()
                }
                .disabled(state.isProcessing)
            }
            NavigationCommands(state: state) { lifecycle.showMainWindow() }
            CloneCommands(state: state) { lifecycle.showMainWindow() }
            CommandGroup(replacing: .help) {
                HelpMenuItems { lifecycle.showMainWindow() }.environmentObject(state)
            }
        }
    }
}

private struct NavigationCommands: Commands {
    @ObservedObject var state: MainViewModel
    let showWindow: () -> Void

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings\u{2026}") { show(.settings(.general)) }.keyboardShortcut(",")
        }
        CommandGroup(before: .toolbar) {
            Button("Overview") { show(.overview) }.keyboardShortcut("1")
            Button("Clones") { show(.library(.all)) }.keyboardShortcut("2")
            Button("Running") { show(.library(.running)) }.keyboardShortcut("3")
            Divider()
        }
    }

    private func show(_ page: Page) {
        showWindow()
        state.open(page)
    }
}

private struct CloneCommands: Commands {
    @ObservedObject var state: MainViewModel
    let showWindow: () -> Void

    var body: some Commands {
        CommandMenu("Clone") {
            let clone = state.selectedClone
            let isOpen = clone.map { state.running.contains($0.profileKey) } ?? false
            Button(isOpen ? "Show" : "Open") { clone.map(state.openProfile) }
                .keyboardShortcut("o")
                .disabled(clone == nil)
            Button("Quit Clone") {
                if let clone { Task { await state.closeProfile(clone) } }
            }
            .disabled(!isOpen)
            Divider()
            Button("Show in Finder") { clone.map(state.revealApp) }
                .keyboardShortcut("r")
                .disabled(clone == nil)
            Button("Show Data Folder") { clone.map(state.showProfileInFinder) }
                .disabled(clone == nil)
            Divider()
            Button("Duplicate\u{2026}") { request(state.requestDuplicate) }
                .disabled(clone == nil || state.isProcessing)
            Button("Back Up\u{2026}") { request(state.requestBackup) }
                .disabled(clone == nil || state.isProcessing)
            Divider()
            Button("Delete\u{2026}") { request(state.requestDelete) }
                .disabled(clone == nil || state.isProcessing)
        }
    }

    private func request(_ action: (Clone) -> Void) {
        showWindow()
        state.selectedClone.map(action)
    }
}

private struct MainWindowOpener: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    let lifecycle: ClonelyLifecycle

    func body(content: Content) -> some View {
        content
            .background { WindowReader { lifecycle.adopt($0) } }
            .onAppear {
                lifecycle.openMainWindow = { openWindow(id: ClonelyApp.mainWindowID) }
            }
    }
}

private struct WindowReader: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        var onWindow: (@MainActor (NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }
}
