import AppKit
import ClonelyKit
import ClonelyUI
import Combine

@MainActor
final class ClonelyLifecycle: NSObject, NSApplicationDelegate {
    var openMainWindow: (() -> Void)?
    private let state = MainViewModel.shared
    private let preferences = ConfigStore.shared
    private var menuBar: StatusItemController?
    private var hotKey: ShortcutManager?
    private weak var mainWindow: NSWindow?
    private var hidesFirstWindow = ConfigStore.shared.opensQuietly
    private var hasShownWindow = !ConfigStore.shared.opensQuietly
    private var subscriptions: Set<AnyCancellable> = []

    private var isWindowOpen: Bool { mainWindow?.isVisible == true || mainWindow?.isMiniaturized == true }

    func applicationWillFinishLaunching(_ notification: Notification) {
        preferences.applyTheme()
        NSApp.setActivationPolicy(hidesFirstWindow && !preferences.showsDockIcon ? .accessory : .regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !hidesFirstWindow { NSApp.activate(ignoringOtherApps: true) }
        menuBar = StatusItemController(state: state, preferences: preferences) { [weak self] in self?.showMainWindow() }
        hotKey = ShortcutManager { [weak self] in self?.menuBar?.togglePanel() }
        NotificationService.shared.openWindow = { [weak self] in self?.showMainWindow() }
        NotificationService.shared.openUpdate = { [weak self] in
            self?.showMainWindow()
            self?.state.presentUpdate(from: ClonelyApp.releaseMonitor)
        }
        NotificationService.shared.connectNotifications()
        bindApplicationEvents()
        ClonelyApp.updateInstaller.removeAbandonedWork()
        Task {
            while !Task.isCancelled {
                await ClonelyApp.releaseMonitor.pollWhenScheduled()
                try? await Task.sleep(nanoseconds: 3_600_000_000_000)
            }
        }
    }

    private func bindApplicationEvents() {
        Publishers.CombineLatest3(preferences.$shortcut, preferences.$showsMenuBarItem, preferences.$isRecordingShortcut)
            .sink { [weak self] shortcut, isShown, isRecording in
                self?.registerShortcut(isShown && !isRecording ? shortcut : nil)
            }
            .store(in: &subscriptions)
        Publishers.CombineLatest(preferences.$showsDockIcon, preferences.$showsMenuBarItem)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in self?.updateDockIcon() }
            .store(in: &subscriptions)
        for name in [NSWindow.willCloseNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.updateDockIcon() }
                .store(in: &subscriptions)
        }
        state.$notices
            .filter { !$0.isEmpty }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.bringUp($0) }
            .store(in: &subscriptions)
        ClonelyApp.releaseMonitor.$offer
            .compactMap { $0 }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.receive($0) }
            .store(in: &subscriptions)
        ClonelyApp.updateSession.$phase
            .filter { $0 == .ready }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.announceReadyUpdate() }
            .store(in: &subscriptions)
    }

    private func registerShortcut(_ shortcut: Shortcut?) {
        guard hotKey?.register(shortcut) == false, let shortcut else { return }
        state.present("\(shortcut.label) is taken", "Another app already uses this shortcut. Choose a different one in Settings.")
        DispatchQueue.main.async { self.preferences.shortcut = nil }
    }

    private func updateDockIcon() {
        let staysInDock = preferences.showsDockIcon || !preferences.showsMenuBarItem || isWindowOpen
        let policy: NSApplication.ActivationPolicy = staysInDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    private func bringUp(_ notices: [Notice]) {
        guard !isWindowOpen, let notice = notices.last else { return }
        if preferences.notifies, preferences.notifiesClones {
            Task {
                if await !NotificationService.shared.post(notice.title, notice.message, id: notice.id.uuidString) { showMainWindow() }
            }
        } else {
            showMainWindow()
        }
    }

    private func receive(_ update: PublishedRelease) {
        let session = ClonelyApp.updateSession
        if session.phase == .ready, session.release != update { session.cancel() }
        if preferences.downloadsUpdates, ClonelyApp.releaseMonitor.pollsForReleases, !state.showsUpdateCheck {
            session.start(update, inBackground: true)
        } else {
            announce(update)
        }
    }

    private func announceReadyUpdate() {
        guard let update = ClonelyApp.updateSession.release, ClonelyApp.updateSession.isInBackground,
              preferences.notifies, preferences.notifiesUpdates, !NSApp.isActive else { return }
        Task {
            _ = await NotificationService.shared.post("Clonely \(update.version) is ready", "Open Clonely and choose Restart and update.",
                                                      id: NotificationService.updatePrefix + update.version)
        }
    }

    private func announce(_ update: PublishedRelease) {
        guard preferences.notifies, preferences.notifiesUpdates, !NSApp.isActive,
              preferences.isFirstMention(ofUpdate: update.version) else { return }
        Task {
            _ = await NotificationService.shared.post("Clonely \(update.version) is available", "Open Clonely to install it.",
                                           id: NotificationService.updatePrefix + update.version)
        }
    }

    func adopt(_ window: NSWindow) {
        mainWindow = window
        guard hidesFirstWindow else { return }
        hidesFirstWindow = false
        window.alphaValue = 0
        DispatchQueue.main.async {
            if !self.hasShownWindow { window.close() }
            window.alphaValue = 1
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let backup = urls.first(where: { $0.pathExtension == CloneBackup.fileExtension }) else { return }
        showMainWindow()
        Task {
            while state.isProcessing || state.hasDialog { try? await Task.sleep(nanoseconds: 100_000_000) }
            state.requestRestore(from: backup)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard state.isProcessing else { return .terminateNow }
        Task {
            while state.isProcessing { try? await Task.sleep(nanoseconds: 100_000_000) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if isWindowOpen || openMainWindow == nil { return true }
        showMainWindow()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        hasShownWindow && !isWindowOpen && !preferences.staysOpen
    }

    func showMainWindow() {
        hasShownWindow = true
        hidesFirstWindow = false
        NSApp.setActivationPolicy(.regular)
        openMainWindow?()
        NSApp.activate(ignoringOtherApps: true)
    }
}
