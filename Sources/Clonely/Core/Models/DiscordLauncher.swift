import Foundation

public enum DiscordLauncher {
    public static let bundleID = "com.hnc.Discord"

    static func isInstalledOriginal(_ app: URL, metadata: [String: Any]? = nil) -> Bool {
        guard let info = metadata ?? ClonePlist.bundleMetadata(of: app) else { return false }
        return info["CFBundleIdentifier"] as? String == bundleID && !isDownloaded(app)
    }

    static func recognizes(_ app: URL, metadata: [String: Any]? = nil) -> Bool {
        guard let info = metadata ?? ClonePlist.bundleMetadata(of: app), isInstalledOriginal(app, metadata: info),
              info["CFBundleExecutable"] as? String == "Discord"
        else { return false }
        let contents = app.appending(path: "Contents")
        let files = FileManager.default
        guard files.isExecutableFile(atPath: contents.appending(path: "MacOS/Discord").path),
              files.isExecutableFile(atPath: contents.appending(path: "Helpers/updater_bootstrap").path),
              let config = try? String(contentsOf: contents.appending(path: "Resources/launcher.conf"), encoding: .utf8)
        else { return false }
        let settings = settings(in: config)
        return settings["channel"] == "stable" && settings["executable"] == "Discord"
    }

    private static func settings(in config: String) -> [String: String] {
        let ignored = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'"))
        return config.split(whereSeparator: \.isNewline).reduce(into: [:]) { settings, line in
            let pair = line.prefix { $0 != "#" }.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { return }
            settings[pair[0].trimmingCharacters(in: ignored)] = pair[1].trimmingCharacters(in: ignored)
        }
    }

    private static func isDownloaded(_ app: URL) -> Bool {
        let folder = app.deletingLastPathComponent()
        let version = folder.lastPathComponent == "launcher" ? folder.deletingLastPathComponent() : folder
        return isRuntimeFolder(version.lastPathComponent)
    }

    static func isRuntimeFolder(_ name: String) -> Bool {
        name.hasPrefix("app-") || name.hasPrefix("phoenix-")
    }

    static func ownsClient(_ bundle: URL, in profile: URL) -> Bool {
        let version = bundle.deletingLastPathComponent()
        return bundle.lastPathComponent == "Discord.app" && isRuntimeFolder(version.lastPathComponent)
            && version.deletingLastPathComponent().standardizedFileURL.path == profile.appending(path: "discord").standardizedFileURL.path
    }
}
