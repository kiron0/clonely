import AppKit
import ClonelyKit

@MainActor
final class AppIconStore: ObservableObject {
    static let shared = AppIconStore()

    private struct Entry {
        let image: NSImage
        let stamp: String
    }

    private struct Badge: Hashable {
        let path: String
        let color: BadgeTint
        let letter: String
    }

    @Published private(set) var revision = 0
    private var clones: [String: Clone] = [:]
    private var icons: [String: Entry] = [:]
    private var badges: [Badge: Entry] = [:]
    private var images: [URL: Entry] = [:]
    private var observers: [NSObjectProtocol] = []

    private init() {
        for name in ["AppleInterfaceThemeChangedNotification", "AppleIconAppearanceThemeChangedNotification"] {
            observers.append(DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.dropOutdated() }
                })
        }
    }

    func indexProfiles(_ current: [Clone]) {
        clones = Dictionary(current.map { ($0.installedBundle.path, $0) }, uniquingKeysWith: { first, _ in first })
        dropOutdated()
    }

    func icon(for path: String) -> NSImage {
        let stamp = stamp(of: path)
        if let entry = icons[path], entry.stamp == stamp { return entry.image }
        let image = load(path)
        icons[path] = Entry(image: image, stamp: stamp)
        return image
    }

    func applyingBadge(_ path: String, color: BadgeTint, letter: String) -> NSImage {
        let key = Badge(path: path, color: color, letter: letter)
        let stamp = stamp(of: path)
        if let entry = badges[key], entry.stamp == stamp { return entry.image }
        let image = ProfileArtwork.applyingBadge(ProfileArtwork.scaledArtwork(icon(for: path), side: 256), color: color, letter: letter)
        badges[key] = Entry(image: image, stamp: stamp)
        return image
    }

    func image(at url: URL) -> NSImage? {
        let stamp = Self.changed(url.path)
        if let entry = images[url], entry.stamp == stamp { return entry.image }
        guard let source = NSImage(contentsOf: url), source.isValid else { return nil }
        let image = ProfileArtwork.scaledArtwork(source, side: 256)
        images[url] = Entry(image: image, stamp: stamp)
        return image
    }

    private func load(_ path: String) -> NSImage {
        guard let clone = clones[path] else { return NSWorkspace.shared.icon(forFile: path) }
        if clone.icon == .sourceArtwork, FileManager.default.fileExists(atPath: clone.sourcePath) {
            return NSWorkspace.shared.icon(forFile: clone.sourcePath)
        }
        return NSImage(contentsOfFile: Self.artworkFilename(path)) ?? NSWorkspace.shared.icon(forFile: path)
    }

    private func dropOutdated() {
        let outdated = icons.contains { $0.value.stamp != stamp(of: $0.key) }
        icons = icons.filter { $0.value.stamp == stamp(of: $0.key) }
        badges = badges.filter { $0.value.stamp == stamp(of: $0.key.path) }
        images = images.filter { $0.value.stamp == Self.changed($0.key.path) }
        if outdated { revision += 1 }
    }

    private func stamp(of path: String) -> String {
        var parts = [IconStyle.current, Self.changed("\(path)/Contents/Info.plist")]
        if let clone = clones[path] {
            parts += [clone.icon.recipeString, Self.changed(Self.artworkFilename(path)), Self.changed("\(clone.sourcePath)/Contents/Info.plist")]
        }
        return parts.joined(separator: "|")
    }

    private static func artworkFilename(_ path: String) -> String { "\(path)/Contents/Resources/\(ClonePlist.artworkFilename)" }

    private static func changed(_ path: String) -> String {
        var info = stat()
        guard lstat(path, &info) == 0 else { return "none" }
        return "\(info.st_ino).\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec).\(info.st_size)"
    }
}
