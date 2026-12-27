import AppKit

public enum CloneIcon: Equatable, Sendable {
    case sourceArtwork
    case marked(BadgeTint, letter: String)
    case importedImage

    public init?(recipeString: String) {
        let parts = recipeString.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        switch (parts.first, parts.count) {
        case ("original", 1): self = .sourceArtwork
        case ("custom", 1): self = .importedImage
        case ("badge", 3):
            guard let color = BadgeTint(rawValue: parts[1]) else { return nil }
            self = .marked(color, letter: CloneNaming.badgeLetter(from: parts[2]))
        default: return nil
        }
    }

    public var recipeString: String {
        switch self {
        case .sourceArtwork: return "original"
        case .importedImage: return "custom"
        case .marked(let color, let letter): return "badge:\(color.rawValue):\(letter)"
        }
    }

    static func file(in wrapper: URL) -> URL {
        wrapper.appendingPathComponent("Contents/Resources").appendingPathComponent(ClonePlist.artworkFilename)
    }

    static func originalFile(of app: URL) -> URL? {
        guard var name = ClonePlist.bundleMetadata(of: app)?["CFBundleIconFile"] as? String, !name.isEmpty, !name.contains("/")
        else { return nil }
        if !name.lowercased().hasSuffix(".icns") { name += ".icns" }
        let file = app.appendingPathComponent("Contents/Resources").appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    static func of(_ wrapper: URL, plist: [String: Any]) -> CloneIcon {
        if let recipeString = (plist[ClonelyPlistKey.icon] as? String).flatMap(CloneIcon.init) { return recipeString }
        if plist["CFBundleIconName"] != nil { return .sourceArtwork }
        let picture = file(in: wrapper)
        if let path = plist[ClonelyPlistKey.sourcePath] as? String, let original = originalFile(of: URL(fileURLWithPath: path)),
           FileManager.default.contentsEqual(atPath: original.path, andPath: picture.path) { return .sourceArtwork }
        guard let image = NSImage(contentsOf: picture) else { return .sourceArtwork }
        return ProfileArtwork.plainBadgeColor(in: image).map { .marked($0, letter: "") } ?? .importedImage
    }
}

public enum IconStyle {
    public static var current: String {
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        let style = global?["AppleIconAppearanceTheme"] as? String ?? "Default"
        guard style.hasSuffix("Automatic") else { return style }
        return "\(style) \(global?["AppleInterfaceStyle"] as? String ?? "Light")"
    }
}
