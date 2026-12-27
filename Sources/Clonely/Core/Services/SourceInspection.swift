import Foundation

public struct SourceBundle: Sendable, Equatable {
    public let url: URL
    public let applicationID, name, executable: String
    public let linkSchemes: [String]

    public init(url location: URL, applicationID id: String, name title: String, executable binary: String, linkSchemes links: [String]) {
        (url, applicationID, name) = (location, id, title)
        (executable, linkSchemes) = (binary, links)
    }
}

public enum SourceInspectionError: PlainError, Equatable {
    case unreadableMetadata, requiredField(String)
    case alreadyClone(String), unsupportedRuntime(String)
    case notYetOpened(String)
    case unsupportedDiscord, olderDiscord
    case iPadApp(String)
    case appStore(String), nativeAppStore(String)
    case browser(String)
    case sharesData(String)

    public var explanation: String {
        switch self {
        case .unreadableMetadata, .requiredField:
            return "This app looks damaged or incomplete. Download it again, then try again."
        case .unsupportedRuntime(let name):
            return "\(name) can\u{2019}t be cloned. Clonely doesn\u{2019}t support this kind of app yet."
        case .unsupportedDiscord:
            return "Clonely doesn\u{2019}t support this version of Discord. Update Discord and Clonely, then try again."
        case .olderDiscord:
            return "This is Discord\u{2019}s older Mac app, and its own updates don\u{2019}t replace it. Download Discord again from its website, put it in your Applications folder in place of this one, open it once, then try again."
        case .alreadyClone(let name):
            return "This is already a clone made by Clonely. Choose the original \(name) instead."
        case .iPadApp(let name):
            return "\(name) is an iPad app, and those can\u{2019}t be cloned."
        case .appStore(let name):
            return "This \(name) came from the App Store, and macOS blocks clones of App Store apps. Download \(name) from its website instead."
        case .nativeAppStore(let name):
            return "\(name) came from the App Store, and macOS blocks clones of App Store apps."
        case .browser(let name):
            return "Clonely doesn\u{2019}t support \(name). For a second account, add a profile in \(name)."
        case .sharesData(let name):
            return "\(name) can\u{2019}t be cloned. It keeps some of its data where every copy can reach it, so a clone would change the original\u{2019}s data too."
        case .notYetOpened(let name):
            return "Open \(name) once first, so macOS can check it. Then come back and make your clone."
        }
    }
}

public enum SourceInspection {
    private static let browsers: Set<String> = [
        "com.google.chrome", "com.microsoft.edgemac", "com.brave.browser", "com.vivaldi.vivaldi", "org.mozilla.firefox",
    ]

    private static func isBrowser(_ identifier: String) -> Bool {
        let name = identifier.lowercased()
        let channel = [".beta", ".dev", ".canary", ".nightly"].first(where: name.hasSuffix) ?? ""
        return browsers.contains(String(name.dropLast(channel.count)))
    }

    public static func containsElectron(_ location: URL) -> Bool {
        let packages = location.appending(path: "Contents/Frameworks")
        let manager = FileManager.default
        if manager.fileExists(atPath: packages.appending(path: "Electron Framework.framework").path) { return true }
        guard manager.fileExists(atPath: location.appending(path: "Contents/Resources/app.asar").path),
              let names = try? manager.contentsOfDirectory(atPath: packages.path) else { return false }
        return names.contains(where: { $0.hasSuffix(" Framework.framework") })
    }

    public static func readSource(_ location: URL) throws -> SourceBundle {
        typealias Failure = SourceInspectionError
        let title = location.deletingPathExtension().lastPathComponent
        func contains(_ relative: String) -> Bool {
            FileManager.default.fileExists(atPath: location.appending(path: relative).path)
        }
        if contains("WrappedBundle") { throw Failure.iPadApp(title) }
        guard let info = ClonePlist.bundleMetadata(of: location) else { throw Failure.unreadableMetadata }
        if info.keys.contains(ClonelyPlistKey.cloneSlug) {
            let parent = info[ClonelyPlistKey.sourcePath] as? String
            throw Failure.alreadyClone(parent.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? title)
        }
        if info["CFBundleIdentifier"] as? String == DiscordLauncher.bundleID {
            guard DiscordLauncher.recognizes(location, metadata: info) else {
                throw containsElectron(location) ? Failure.olderDiscord : .unsupportedDiscord
            }
        } else if !containsElectron(location) {
            if contains("Contents/_MASReceipt/receipt") { throw Failure.nativeAppStore(title) }
            throw isBrowser(info["CFBundleIdentifier"] as? String ?? "") ? Failure.browser(title) : .unsupportedRuntime(title)
        }
        func required(_ field: String) throws -> String {
            guard let value = info[field] as? String, !value.isEmpty else { throw Failure.requiredField(field) }
            return value
        }
        let id = try required("CFBundleIdentifier")
        if CodeEditor.sharesData(location, applicationID: id) { throw Failure.sharesData(title) }
        let binary = try required("CFBundleExecutable")
        if binary.contains("/") || [".", ".."].contains(binary) { throw Failure.requiredField("CFBundleExecutable") }
        if contains("Contents/_MASReceipt/receipt") { throw Failure.appStore(title) }
        if BundleCopy.awaitsFirstOpen(location) { throw Failure.notYetOpened(title) }
        return .init(url: location, applicationID: id, name: title, executable: binary, linkSchemes: SchemeRegistry.schemes(in: info))
    }
}
