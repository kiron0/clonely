import Foundation

public enum CloneStoreError: PlainError, Equatable {
    case unsafeProfileKey(String)
    case conflictingCopies(String)
    case trashFailed(String)

    public var explanation: String {
        switch self {
        case .unsafeProfileKey:
            return "Clonely didn\u{2019}t recognize this clone, so nothing was changed."
        case .conflictingCopies(let title):
            return "More than one copy of \(title) uses the same data. Move the extra app out of Applications and try again."
        case .trashFailed:
            return "macOS couldn\u{2019}t move it to the Trash, so nothing more was deleted. Check that nothing is using it, then try again."
        }
    }
}

public struct Clone: Equatable, Identifiable, Sendable {
    public var id: String { profileKey }
    public let installedBundle: URL
    public let name, profileKey, sourceID, sourcePath: String
    public let linkSchemes: [String]
    public let browserData: URL
    public let copiedRelease, bootstrapRevision: String?
    public var icon: CloneIcon = .importedImage
    public var iconStyle: String?

    public var applicationID: String { ClonelyPlistKey.cloneNamespace + profileKey }
}

public enum CloneStore {
    static func acceptsProfileKey(_ value: String) -> Bool {
        value.split(separator: "-", omittingEmptySubsequences: false).allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) }
        }
    }

    static func applications(in folder: URL) -> [URL] {
        let entries = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [], options: .skipsHiddenFiles)
        return (entries ?? []).filter { $0.pathExtension == "app" }
    }

    static func uniqueInstallation(in folder: URL, key: String, title: String) throws -> URL? {
        let matches = applications(in: folder).filter { ClonePlist.storedKey(of: $0) == key }
        guard matches.count <= 1 else { throw CloneStoreError.conflictingCopies(title) }
        return matches.first
    }

    public static func discoverProfiles(installFolder folder: URL, userHome home: String) -> [Clone] {
        let found = applications(in: folder).compactMap { location -> Clone? in
            guard let fields = ClonePlist.bundleMetadata(of: location), let config = LaunchManifest(metadata: fields) else { return nil }
            return Clone(installedBundle: location, name: config.name, profileKey: config.profileKey,
                         sourceID: config.sourceID, sourcePath: config.sourcePath,
                         linkSchemes: SchemeRegistry.schemes(in: fields),
                         browserData: CloneData.browserFolder(profileKey: config.profileKey, userHome: home),
                         copiedRelease: config.copiedRelease, bootstrapRevision: config.bootstrapRevision,
                         icon: .of(location, plist: fields), iconStyle: fields[ClonelyPlistKey.iconStyle] as? String)
        }
        let profiles = Dictionary(grouping: found, by: \.profileKey)
        return profiles.values.compactMap { copies in
            copies.min { left, right in
                let a = left.installedBundle.lastPathComponent == left.name + ".app"
                let b = right.installedBundle.lastPathComponent == right.name + ".app"
                return a == b ? left.installedBundle.path < right.installedBundle.path : a
            }
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func allocatedBytes(of item: Clone) -> Int64 {
        Self.size(ofFolder: item.browserData.deletingLastPathComponent())
    }

    public static func trashInstallation(_ item: Clone, removeProfile erase: Bool,
                              trash move: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) throws {
        guard acceptsProfileKey(item.profileKey) else { throw CloneStoreError.unsafeProfileKey(item.profileKey) }
        let folder = item.installedBundle.deletingLastPathComponent()
        guard let current = try uniqueInstallation(in: folder, key: item.profileKey, title: item.name),
              current.standardizedFileURL.path == item.installedBundle.standardizedFileURL.path else {
            throw CloneStoreError.unsafeProfileKey(item.profileKey)
        }
        func discardIfPresent(_ path: URL) throws {
            if FileManager.default.fileExists(atPath: path.path) {
                do { try move(path) }
                catch { throw CloneStoreError.trashFailed(path.lastPathComponent) }
            }
        }
        do { try KeptData.remember(item) } catch { PlainLanguage.record(error) }
        do { try discardIfPresent(item.installedBundle) } catch {
            KeptData.forget(item)
            throw error
        }
        AppRegistry.forget([item.installedBundle])
        if erase {
            let folder = item.browserData.deletingLastPathComponent()
            let library = (0..<3).reduce(folder) { parent, _ in parent.deletingLastPathComponent() }
            try discardIfPresent(folder)
            try CloneData.systemLeftovers(applicationID: item.applicationID, library: library).forEach(discardIfPresent)
        }
    }

    public static func leftoverData(userHome: String, clones: [Clone]) -> [URL] {
        let root = CloneData.profileRoot(userHome)
        let kept = Set(clones.map(\.profileKey))
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])) ?? []
        return folders.filter { folder in
            let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return values?.isDirectory == true && values?.isSymbolicLink != true
                && acceptsProfileKey(folder.lastPathComponent) && !kept.contains(folder.lastPathComponent)
        }.sorted { $0.path < $1.path }
    }

    public static func size(ofFolder folder: URL) -> Int64 {
        let fields: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(fields))
        return items?.reduce(Int64.zero) { sum, item in
            guard let path = item as? URL, let attributes = try? path.resourceValues(forKeys: fields) else { return sum }
            return sum + Int64(attributes.totalFileAllocatedSize ?? 0)
        } ?? 0
    }

    static let stagingPrefix = ".clonely-staging-"
    static let previousPrefix = ".clonely-previous-"

    public static func recoverInterruptedBuilds(in installFolder: URL, now: Date = Date()) {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: installFolder, includingPropertiesForKeys: [.attributeModificationDateKey])) ?? []
        let hidden = items.filter { $0.lastPathComponent.hasPrefix(stagingPrefix) || $0.lastPathComponent.hasPrefix(previousPrefix) }
        guard !hidden.isEmpty else { return }
        let present = Set(items.filter { $0.pathExtension == "app" && !$0.lastPathComponent.hasPrefix(".") }.compactMap(ClonePlist.storedKey))
        for item in hidden {
            let age: TimeInterval = item.lastPathComponent.hasPrefix(previousPrefix) ? 60 : 3600
            let changed = (try? item.resourceValues(forKeys: [.attributeModificationDateKey]))?.attributeModificationDate
            guard let changed, now.timeIntervalSince(changed) >= age else { continue }
            if item.lastPathComponent.hasPrefix(previousPrefix), let profileKey = ClonePlist.storedKey(of: item), !present.contains(profileKey),
               let name = ClonePlist.bundleMetadata(of: item)?[ClonelyPlistKey.cloneName] as? String, CloneName.problem(with: name) == nil {
                try? fm.moveItem(at: item, to: installFolder.appendingPathComponent("\(name).app"))
            } else {
                try? fm.removeItem(at: item)
            }
        }
    }
}
