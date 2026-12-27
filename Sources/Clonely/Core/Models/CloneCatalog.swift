import Foundation

public enum SidebarFilter: Hashable {
    case all
    case running
    case app(String)

    public func includes(_ clone: Clone, running: Set<String>) -> Bool {
        switch self {
        case .all: return true
        case .running: return running.contains(clone.profileKey)
        case .app(let applicationID): return clone.sourceID == applicationID
        }
    }
}

public struct SourceApp: Equatable, Identifiable {
    public let applicationID: String
    public let name: String
    public let path: String
    public let cloneCount: Int
    public var id: String { applicationID }

    public static func groupedSources(from clones: [Clone]) -> [SourceApp] {
        Dictionary(grouping: clones, by: \.sourceID)
            .map { applicationID, members in
                SourceApp(applicationID: applicationID, name: members[0].sourceTitle,
                          path: members[0].sourcePath, cloneCount: members.count)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

public struct CloneGroup: Identifiable {
    public let app: SourceApp
    public let clones: [Clone]
    public var id: String { app.id }
}

public enum CloneOrder: String, CaseIterable {
    case name = "Name"
    case size = "Data size"

    public func arrange(_ clones: [Clone], sizes: [String: Int64]) -> [CloneGroup] {
        let groups = SourceApp.groupedSources(from: clones).map { app in
            CloneGroup(app: app, clones: clones.filter { $0.sourceID == app.applicationID })
        }
        guard self == .size else { return groups }
        func size(_ clone: Clone) -> Int64 { sizes[clone.profileKey] ?? 0 }
        func total(_ group: CloneGroup) -> Int64 { group.clones.reduce(0) { $0 + size($1) } }
        return groups
            .map { CloneGroup(app: $0.app, clones: $0.clones.sorted { size($0) > size($1) }) }
            .sorted { total($0) > total($1) }
    }
}

public extension Clone {
    var sourceTitle: String {
        URL(fileURLWithPath: sourcePath).deletingPathExtension().lastPathComponent
    }
}

public enum CloneNaming {
    public static func suggestion(sourceTitle: String, existing: [String]) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        var number = 2
        while taken.contains("\(sourceTitle) \(number)".lowercased()) { number += 1 }
        return "\(sourceTitle) \(number)"
    }

    public static func badgeLetter(name: String, sourceTitle: String) -> String {
        func words(_ text: String) -> [Substring] { text.split { !$0.isLetter && !$0.isNumber } }
        let appWords = Set(words(sourceTitle).map { $0.lowercased() })
        let named = words(name)
        let word = named.first { !appWords.contains($0.lowercased()) } ?? named.first
        return badgeLetter(from: word.map(String.init) ?? "")
    }

    public static func badgeLetter(from typed: String) -> String {
        guard let letter = typed.first(where: canBeBadge) else { return "" }
        let capital = letter.uppercased()
        return capital.count == 1 ? capital : String(letter)
    }

    public static func badgeLetter(typing proposed: String, over original: String, at selection: NSRange) -> String {
        guard proposed.count > 1 || proposed.first.map(canBeBadge) == false else { return badgeLetter(from: proposed) }
        let text = proposed as NSString
        let length = text.length - ((original as NSString).length - selection.length)
        guard length > 0, selection.location + length <= text.length else { return badgeLetter(from: proposed) }
        let typed = badgeLetter(from: text.substring(with: NSRange(location: selection.location, length: length)))
        return typed.isEmpty ? badgeLetter(from: original) : typed
    }

    private static func canBeBadge(_ character: Character) -> Bool {
        if character.isLetter || character.isNumber { return true }
        guard let scalar = character.unicodeScalars.first else { return false }
        return scalar.properties.isEmojiPresentation || scalar.properties.isEmoji && character.unicodeScalars.count > 1
    }

    public static func isTaken(_ name: String, by existing: [String]) -> Bool {
        existing.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    public static func available(_ name: String, existing: [String]) -> String {
        isTaken(name, by: existing) ? suggestion(sourceTitle: name, existing: existing) : name
    }
}

public enum InstalledApps {
    public static func defaultDirectories(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
    }

    public static func findSource(applicationID: String, among candidates: [URL]) -> URL? {
        candidates.first {
            !$0.pathComponents.contains(".Trash") && Bundle(url: $0)?.bundleIdentifier == applicationID
                && (applicationID != DiscordLauncher.bundleID || DiscordLauncher.recognizes($0))
        }
    }

    public static func supported(in directories: [URL]) -> [URL] {
        survey(in: directories).filter(\.isSupported).map(\.url)
    }

    public static func survey(in directories: [URL]) -> [AppSupport] {
        directories
            .flatMap {
                (try? FileManager.default.contentsOfDirectory(
                    at: $0, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            }
            .filter { $0.pathExtension == "app" }
            .compactMap(AppSupport.init)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

public struct AppSupport: Identifiable, Equatable, Sendable {
    public let url: URL
    public let version: String?
    public let obstacle: String?
    public let applicationID: String?

    public var id: String { url.path }
    public var name: String { url.deletingPathExtension().lastPathComponent }
    public var isSupported: Bool { obstacle == nil }

    public init?(_ url: URL) {
        self.url = url
        version = ClonePlist.releaseLabel(ofBundleAt: url)?.split(separator: " ").first.map(String.init)
        applicationID = Bundle(url: url)?.bundleIdentifier
        guard applicationID != Bundle.main.bundleIdentifier || Bundle.main.bundleIdentifier == nil else { return nil }
        do {
            _ = try SourceInspection.readSource(url)
            obstacle = nil
        } catch SourceInspectionError.alreadyClone {
            return nil
        } catch let error as PlainError {
            obstacle = error.explanation
        } catch {
            obstacle = PlainLanguage.explain(error)
        }
    }
}
