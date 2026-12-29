import AppKit
import ClonelyKit
import ClonelyUI

enum IconClick: String {
    case panel, overview
}

enum DefaultIcon: String {
    case sourceArtwork = "original", marked = "badge"

    var mode: IconDraft.Mode { self == .sourceArtwork ? .sourceArtwork : .marked }
}

@MainActor
final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()

    private enum Key {
        static let canvas = "appearance.canvas"
        static let stillness = "appearance.reducesMotion"
        static let menuBarItem = "menuBar.isShown"
        static let runningCount = "menuBar.showsRunningCount"
        static let iconClick = "menuBar.click"
        static let keepsRunning = "window.keepsRunning"
        static let dockIcon = "window.showsDockIcon"
        static let background = "window.startsInBackground"
        static let shortcut = "shortcut.panel"
        static let defaultIcon = "clones.defaultIcon"
        static let opensNew = "clones.opensAfterCreating"
        static let notifies = "notifications.isOn"
        static let notifiesUpdates = "notifications.updates"
        static let notifiesClones = "notifications.clones"
        static let announcedUpdate = "notifications.announcedUpdate"
        static let downloadsUpdates = "update.downloadsAutomatically"
        static let all = [downloadsUpdates, canvas, stillness, menuBarItem, runningCount, iconClick, keepsRunning, dockIcon, background, shortcut,
                          defaultIcon, opensNew, notifies, notifiesUpdates, notifiesClones,
                          SharedPreferences.theme, SharedPreferences.routesLinks, SharedPreferences.suggestsRelaunch]
    }

    private let store: UserDefaults

    @Published var theme: ThemeChoice { didSet { save(theme.rawValue, SharedPreferences.theme); applyTheme() } }
    @Published var canvas: CanvasPattern { didSet { save(canvas.rawValue, Key.canvas) } }
    @Published var reducesMotion: Bool { didSet { save(reducesMotion, Key.stillness) } }
    @Published var showsMenuBarItem: Bool { didSet { save(showsMenuBarItem, Key.menuBarItem) } }
    @Published var showsRunningCount: Bool { didSet { save(showsRunningCount, Key.runningCount) } }
    @Published var iconClick: IconClick { didSet { save(iconClick.rawValue, Key.iconClick) } }
    @Published var keepsRunning: Bool { didSet { save(keepsRunning, Key.keepsRunning) } }
    @Published var showsDockIcon: Bool { didSet { save(showsDockIcon, Key.dockIcon) } }
    @Published var startsInBackground: Bool { didSet { save(startsInBackground, Key.background) } }
    @Published var shortcut: Shortcut? { didSet { save(shortcut.flatMap { try? JSONEncoder().encode($0) }, Key.shortcut) } }
    @Published var isRecordingShortcut = false
    @Published var defaultIcon: DefaultIcon { didSet { save(defaultIcon.rawValue, Key.defaultIcon) } }
    @Published var opensAfterCreating: Bool { didSet { save(opensAfterCreating, Key.opensNew) } }
    @Published var routesLinks: Bool { didSet { save(routesLinks, SharedPreferences.routesLinks) } }
    @Published var suggestsRelaunch: Bool { didSet { save(suggestsRelaunch, SharedPreferences.suggestsRelaunch) } }
    @Published var notifies: Bool { didSet { save(notifies, Key.notifies) } }
    @Published var notifiesUpdates: Bool { didSet { save(notifiesUpdates, Key.notifiesUpdates) } }
    @Published var downloadsUpdates: Bool { didSet { save(downloadsUpdates, Key.downloadsUpdates) } }
    @Published var notifiesClones: Bool { didSet { save(notifiesClones, Key.notifiesClones) } }

    init(store: UserDefaults = .standard) {
        self.store = store
        func flag(_ key: String, _ fallback: Bool) -> Bool { store.object(forKey: key) as? Bool ?? fallback }
        func choice<Choice: RawRepresentable>(_ key: String, _ fallback: Choice) -> Choice where Choice.RawValue == String {
            store.string(forKey: key).flatMap(Choice.init) ?? fallback
        }
        theme = .saved(in: store, key: SharedPreferences.theme)
        canvas = choice(Key.canvas, .mist)
        reducesMotion = flag(Key.stillness, false)
        showsMenuBarItem = flag(Key.menuBarItem, true)
        showsRunningCount = flag(Key.runningCount, false)
        iconClick = choice(Key.iconClick, .panel)
        keepsRunning = flag(Key.keepsRunning, true)
        showsDockIcon = flag(Key.dockIcon, true)
        startsInBackground = flag(Key.background, false)
        shortcut = store.data(forKey: Key.shortcut).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
        defaultIcon = choice(Key.defaultIcon, .sourceArtwork)
        opensAfterCreating = flag(Key.opensNew, false)
        routesLinks = flag(SharedPreferences.routesLinks, true)
        suggestsRelaunch = flag(SharedPreferences.suggestsRelaunch, true)
        notifies = flag(Key.notifies, false)
        notifiesUpdates = flag(Key.notifiesUpdates, true)
        notifiesClones = flag(Key.notifiesClones, true)
        downloadsUpdates = flag(Key.downloadsUpdates, false)
    }

    var staysOpen: Bool { showsMenuBarItem && keepsRunning }
    var opensQuietly: Bool { showsMenuBarItem && startsInBackground }

    func startingIcon(forFirstClone isFirst: Bool) -> IconDraft.Mode {
        isFirst && store.object(forKey: Key.defaultIcon) == nil ? .marked : defaultIcon.mode
    }

    func isFirstMention(ofUpdate version: String) -> Bool {
        guard store.string(forKey: Key.announcedUpdate) != version else { return false }
        store.set(version, forKey: Key.announcedUpdate)
        return true
    }

    func applyTheme() { NSApp?.appearance = theme.appearance }

    func reset() {
        for key in Key.all { store.removeObject(forKey: key) }
        defer { for key in Key.all { store.removeObject(forKey: key) } }
        let fresh = ConfigStore(store: store)
        theme = fresh.theme
        canvas = fresh.canvas
        reducesMotion = fresh.reducesMotion
        showsMenuBarItem = fresh.showsMenuBarItem
        showsRunningCount = fresh.showsRunningCount
        iconClick = fresh.iconClick
        keepsRunning = fresh.keepsRunning
        showsDockIcon = fresh.showsDockIcon
        startsInBackground = fresh.startsInBackground
        shortcut = nil
        defaultIcon = fresh.defaultIcon
        opensAfterCreating = fresh.opensAfterCreating
        routesLinks = fresh.routesLinks
        suggestsRelaunch = fresh.suggestsRelaunch
        notifies = fresh.notifies
        notifiesUpdates = fresh.notifiesUpdates
        notifiesClones = fresh.notifiesClones
        downloadsUpdates = fresh.downloadsUpdates
    }

    private func save(_ value: Any?, _ key: String) {
        if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
    }
}
