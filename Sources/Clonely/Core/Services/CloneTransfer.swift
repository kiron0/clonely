import AppleArchive
import CryptoKit
import Foundation
import System

public enum CloneTransferError: PlainError, Equatable {
    case openedMeanwhile(String)
    case wrongPassword
    case notABackup
    case damagedBackup
    case madeByNewerClonely
    case originalMissing(String)
    case originalTooOld(app: String, version: String)
    case notEnoughSpace

    public var explanation: String {
        switch self {
        case .openedMeanwhile(let name):
            return "\(name) was opened while Clonely was reading its data. Quit it, then try again."
        case .wrongPassword:
            return "That password doesn\u{2019}t open this backup. Check it and try again."
        case .notABackup:
            return "This file isn\u{2019}t a Clonely backup. Choose a file that ends in .\(CloneBackup.fileExtension)."
        case .damagedBackup:
            return "This backup is incomplete or was changed, so nothing was restored. Use another copy of the file if you have one."
        case .madeByNewerClonely:
            return "This backup was made with a newer version of Clonely. Update Clonely, then try again."
        case .originalMissing(let app):
            return "This backup is for \(app), which isn\u{2019}t on this Mac. Install \(app), then restore the backup again."
        case .originalTooOld(let app, let version):
            return "This backup was made with \(app) \(version), which is newer than the one on this Mac. Update \(app), then restore the backup again."
        case .notEnoughSpace:
            return "There isn\u{2019}t enough free space for this. Free up some space or choose another disk, then try again."
        }
    }
}

public enum CloneTransfer {
    static let workPrefix = ".clonely-work-"

    private static let launcherFiles: Set<String> = ["downgrade-ack", "resync.lock", KeptData.filename]

    private static let cacheNames: Set<String> = [
        "Cache", "Code Cache", "CachedData", "GPUCache", "ShaderCache", "GrShaderCache", "DawnCache",
        "DawnGraphiteCache", "DawnWebGPUCache", "Crashpad",
    ]

    public static func withWorkFolder<Result>(in root: URL, _ body: (URL) throws -> Result) throws -> Result {
        let folder = root.appendingPathComponent("\(workPrefix)\(UUID().uuidString)", isDirectory: true)
        try CloneData.createPrivateDirectory(at: root)
        try CloneData.createPrivateDirectory(at: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }

    public static func removeAbandonedWork(in root: URL, now: Date = Date()) {
        let fm = FileManager.default
        for item in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        where item.lastPathComponent.hasPrefix(workPrefix) {
            let changed = (try? item.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let changed, now.timeIntervalSince(changed) > 3600 { try? fm.removeItem(at: item) }
        }
    }

    public static func reservedProfileKeys(in root: URL, clones: [Clone]) -> Set<String> {
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return Set(clones.map(\.profileKey)).union(folders)
    }

    public static func copyData(from source: URL, to destination: URL, sourceID: String? = nil) throws {
        guard FileManager.default.fileExists(atPath: source.path) else {
            return try CloneData.createPrivateDirectory(at: destination)
        }
        let discord = sourceID == DiscordLauncher.bundleID
        try copyFolder(source, to: destination, path: [], ancestors: [], discord: discord, special: specialFolders(in: source, discord: discord))
    }

    private static func specialFolders(in source: URL, discord: Bool) -> Set<String> {
        var special: Set<String> = [""]
        let start = source.path.utf8.count + 1
        FolderWalk.visit(source) { path, item in
            guard item.fts_level > 0 else { return }
            let parts = String(decoding: String(cString: path).utf8.dropFirst(start), as: UTF8.self).split(separator: "/").map(String.init)
            let isPlain = [FTS_D, FTS_F].contains(Int32(item.fts_info))
            guard !isPlain || isDisposable(parts.last ?? "", in: parts.dropLast(), discord: discord) else { return }
            for depth in 1..<max(parts.count, 1) { special.insert(parts.prefix(depth).joined(separator: "/")) }
        }
        return special
    }

    public static func redirectPaths(in folder: URL, from former: String) throws {
        let fm = FileManager.default
        let code = folder.appending(path: ClaudeCode.folderName)
        let plugins = (try? fm.contentsOfDirectory(at: code.appending(path: "plugins"), includingPropertiesForKeys: nil)) ?? []
        let settings = [code.appending(path: "settings.json"), code.appending(path: ".claude.json"), folder.appending(path: "codex-home/config.toml")]
        func escaped(_ path: String) -> String { path.replacingOccurrences(of: "/", with: "\\/") }
        let (old, new) = (former + "/", folder.path + "/")
        for file in plugins.filter({ $0.pathExtension == "json" }) + settings {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let changed = text.replacingOccurrences(of: old, with: new).replacingOccurrences(of: escaped(old), with: escaped(new))
            guard changed != text else { continue }
            let mode = try fm.attributesOfItem(atPath: file.path)[.posixPermissions] ?? 0o600
            try Data(changed.utf8).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
        }
    }

    private static func copyFolder(_ source: URL, to destination: URL, path: [String], ancestors: [URL], discord: Bool,
                                   special: Set<String>) throws {
        let fm = FileManager.default
        let opened = ancestors + [source.resolvingSymlinksInPath()]
        try CloneData.createPrivateDirectory(at: destination)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        for item in try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: keys) {
            let name = item.lastPathComponent
            guard !isDisposable(name, in: path, discord: discord) else { continue }
            var origin = item
            var values = try item.resourceValues(forKeys: Set(keys))
            if values.isSymbolicLink == true {
                guard path + [name] != [CodeEditor.userDataName], let linked = linkedItem(at: item, inside: opened) else { continue }
                origin = linked
                values = try linked.resourceValues(forKeys: Set(keys))
            }
            let target = destination.appendingPathComponent(name)
            if values.isDirectory == true {
                let inside = path + [name]
                if origin == item, !special.contains(inside.joined(separator: "/")),
                   clonefile(item.path, target.path, UInt32(CLONE_NOFOLLOW)) == 0 { continue }
                try copyFolder(origin, to: target, path: inside, ancestors: opened, discord: discord, special: special)
            } else if values.isRegularFile == true {
                try fm.copyItem(at: origin, to: target)
            }
        }
    }

    private static func linkedItem(at link: URL, inside opened: [URL]) -> URL? {
        let linked = link.resolvingSymlinksInPath()
        guard let root = opened.first, linked.path.hasPrefix(root.path + "/"), !opened.contains(where: { $0.path == linked.path }),
              FileManager.default.fileExists(atPath: linked.path) else { return nil }
        return linked
    }

    private static func isDisposable<Path: Collection>(_ name: String, in path: Path, discord: Bool) -> Bool where Path.Element == String {
        let path = Array(path)
        if name == ".DS_Store" || path.isEmpty && launcherFiles.contains(name) { return true }
        if name.hasPrefix(".refresh-"), [["codex-home", "computer-use"], ["codex-home", "skydive"]].contains(path) { return true }
        let discordRoot = discord && path == ["data", "discord"]
        if discordRoot && (DiscordLauncher.isRuntimeFolder(name) || name.hasPrefix("installer.db")
            || ["download-app", "install-state", "logs", "sentry"].contains(name)) { return true }
        let isProfile = discordRoot || path == ["data"] || path.count == 3 && path.starts(with: ["data", "Partitions"])
        return isProfile && (cacheNames.contains(name) || name.hasPrefix("Singleton"))
    }

    public static func icon(of clone: Clone) -> ArtworkChoice {
        let file = CloneIcon.file(in: clone.installedBundle)
        switch clone.icon {
        case .sourceArtwork: return .sourceArtwork
        case .marked(let color, let letter): return .marked(color, letter: letter)
        case .importedImage: return FileManager.default.fileExists(atPath: file.path) ? .importedImage(file) : .sourceArtwork
        }
    }
}

public struct BackupManifest: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case format, name, appBundleID, icon, date, folder
        case sourceTitle = "appName"
        case releaseNumber = "appVersion"
    }

    public static let currentFormat = 1

    public let format: Int
    public let name: String
    public let sourceTitle: String
    public let appBundleID: String
    public let releaseNumber: String?
    public let icon: String
    public let date: Date
    public var folder: String?
}

public struct OpenedBackup {
    public let manifest: BackupManifest
    public let contents: URL
    public let icon: ArtworkChoice
}

public enum CloneBackup {
    public static let fileExtension = "clonelybackup"

    private static let manifestName = "manifest.json"
    private static let assetName = "icon.icns"
    private static let contentsName = "contents"
    private static let marker = Data("AEA1".utf8)

    public static func fileName(for clone: Clone, date: Date = Date(), timeZone: TimeZone = .current) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return "\(clone.name) \(day).\(fileExtension)"
    }

    @discardableResult
    public static func write(_ clone: Clone, password: String, to destination: URL, workRoot: URL,
                             isStillClosed: () -> Bool = { true }) throws -> UUID {
        let identifier = UUID()
        try CloneTransfer.withWorkFolder(in: workRoot) { work in
            let fm = FileManager.default
            try CloneTransfer.copyData(from: clone.browserData.deletingLastPathComponent(),
                                          to: work.appendingPathComponent(contentsName), sourceID: clone.sourceID)
            guard isStillClosed() else { throw CloneTransferError.openedMeanwhile(clone.name) }
            let icon = CloneTransfer.icon(of: clone)
            if case .importedImage(let file) = icon { try fm.copyItem(at: file, to: work.appendingPathComponent(assetName)) }
            let manifest = BackupManifest(
                format: BackupManifest.currentFormat, name: clone.name, sourceTitle: clone.sourceTitle,
                appBundleID: clone.sourceID, releaseNumber: clone.copiedRelease,
                icon: clone.icon.recipeString, date: Date(),
                folder: clone.browserData.deletingLastPathComponent().path)
            try JSONEncoder().encode(manifest).write(to: work.appendingPathComponent(manifestName))

            let folder = destination.deletingLastPathComponent()
            try requireSpace(CloneStore.size(ofFolder: work), at: folder)
            let partial = folder.appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString.prefix(8))")
            do {
                try encrypt(work, password: password, identifier: identifier, to: partial)
                if fm.fileExists(atPath: destination.path) {
                    _ = try fm.replaceItemAt(destination, withItemAt: partial)
                } else {
                    try fm.moveItem(at: partial, to: destination)
                }
            } catch {
                try? fm.removeItem(at: partial)
                throw error
            }
        }
        return identifier
    }

    public static func identifier(of file: URL) -> UUID? {
        guard let input = ArchiveByteStream.fileStream(path: FilePath(file.path), mode: .readOnly, options: [], permissions: [])
        else { return nil }
        defer { try? input.close() }
        return ArchiveEncryptionContext(from: input)?.authData.flatMap { String(data: $0, encoding: .utf8) }.flatMap(UUID.init)
    }

    public static func open(_ file: URL, password: String, in work: URL) throws -> OpenedBackup {
        let handle = try FileHandle(forReadingFrom: file)
        let start = try handle.read(upToCount: marker.count)
        try handle.close()
        guard start == marker else { throw CloneTransferError.notABackup }
        try decrypt(file, password: password, into: work)
        guard let data = try? Data(contentsOf: work.appendingPathComponent(manifestName)) else { throw CloneTransferError.damagedBackup }
        if let format = try? JSONDecoder().decode(FormatOnly.self, from: data), format.format > BackupManifest.currentFormat {
            throw CloneTransferError.madeByNewerClonely
        }
        let contents = work.appendingPathComponent(contentsName)
        guard let manifest = try? JSONDecoder().decode(BackupManifest.self, from: data),
              FileManager.default.fileExists(atPath: contents.path),
              CloneName.problem(with: manifest.name) == nil
        else { throw CloneTransferError.damagedBackup }
        let file = work.appendingPathComponent(assetName)
        let icon: ArtworkChoice
        switch CloneIcon(recipeString: manifest.icon) {
        case .marked(let color, let letter): icon = .marked(color, letter: letter)
        case .importedImage where FileManager.default.fileExists(atPath: file.path): icon = .importedImage(file)
        default: icon = .sourceArtwork
        }
        return OpenedBackup(manifest: manifest, contents: contents, icon: icon)
    }

    public static func validateRestore(_ manifest: BackupManifest, installedVersion: String?) throws {
        guard LaunchPolicy.compareReleases(savedRelease: manifest.releaseNumber, installed: installedVersion) == .sourceOlder else { return }
        let version = manifest.releaseNumber?.split(separator: " ").first.map(String.init) ?? ""
        throw CloneTransferError.originalTooOld(app: manifest.sourceTitle, version: version)
    }

    private struct FormatOnly: Decodable { let format: Int }

    private static func requireSpace(_ size: Int64, at folder: URL) throws {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? folder.resourceValues(forKeys: keys),
              let free = freeSpace(important: values.volumeAvailableCapacityForImportantUsage, plain: values.volumeAvailableCapacity) else { return }
        if free < size { throw CloneTransferError.notEnoughSpace }
    }

    static func freeSpace(important: Int64?, plain: Int?) -> Int64? {
        if let important, important > 0 { return important }
        return plain.map(Int64.init)
    }

    private static func archivePassword(for password: String) -> String {
        let digest = SHA256.hash(data: Data(password.precomposedStringWithCanonicalMapping.utf8))
        return "clonely-backup-1:" + digest.map { String(format: "%02x", $0) }.joined()
    }

    static func encrypt(_ folder: URL, password: String, identifier: UUID, to file: URL) throws {
        let context = ArchiveEncryptionContext(profile: .hkdf_sha256_aesctr_hmac__scrypt__none, compressionAlgorithm: .lzfse)
        try context.setPassword(archivePassword(for: password))
        context.authData = Data(identifier.uuidString.utf8)
        guard let keys = ArchiveHeader.FieldKeySet("TYP,PAT,DAT,MOD,MTM"),
              let output = ArchiveByteStream.fileStream(path: FilePath(file.path), mode: .writeOnly, options: [.create, .exclusiveCreate],
                                                        permissions: FilePermissions(rawValue: 0o600))
        else { throw CocoaError(.fileWriteUnknown) }
        defer { try? output.close() }
        guard let encrypted = ArchiveByteStream.encryptionStream(writingTo: output, encryptionContext: context)
        else { throw CocoaError(.fileWriteUnknown) }
        do {
            guard let archive = ArchiveStream.encodeStream(writingTo: encrypted) else { throw CocoaError(.fileWriteUnknown) }
            do { try archive.writeDirectoryContents(archiveFrom: FilePath(folder.path), keySet: keys) } catch {
                try? archive.close()
                throw error
            }
            try archive.close()
        } catch {
            try? encrypted.close()
            throw error
        }
        try encrypted.close()
    }

    private static func decrypt(_ file: URL, password: String, into folder: URL) throws {
        guard let input = ArchiveByteStream.fileStream(path: FilePath(file.path), mode: .readOnly, options: [], permissions: [])
        else { throw CocoaError(.fileReadUnknown) }
        defer { try? input.close() }
        guard let context = ArchiveEncryptionContext(from: input), context.encryptionMode == .scrypt
        else { throw CloneTransferError.notABackup }
        try context.setPassword(archivePassword(for: password))
        guard let decrypted = ArchiveByteStream.decryptionStream(readingFrom: input, encryptionContext: context)
        else { throw CloneTransferError.wrongPassword }
        defer { try? decrypted.close() }
        guard let archive = ArchiveStream.decodeStream(readingFrom: decrypted) else { throw CloneTransferError.damagedBackup }
        defer { try? archive.close() }
        while let header = try reading({ try archive.readHeader() }) {
            try extract(header, from: archive, into: folder)
        }
    }

    private static func reading<Value>(_ body: () throws -> Value) throws -> Value {
        do { return try body() } catch { throw CloneTransferError.damagedBackup }
    }

    static func destination(for path: String, in folder: URL) -> URL? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.contains("\0"), parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return parts.reduce(folder) { $0.appendingPathComponent(String($1)) }
    }

    private static func extract(_ header: ArchiveHeader, from archive: ArchiveStream, into folder: URL) throws {
        guard case .string(_, let path)? = header.field(forKey: ArchiveHeader.FieldKey("PAT")),
              case .uint(_, let kind)? = header.field(forKey: ArchiveHeader.FieldKey("TYP"))
        else { throw CloneTransferError.damagedBackup }
        let isFolder = kind == UInt64(UInt8(ascii: "D"))
        if path.isEmpty, isFolder { return }
        guard isFolder || kind == UInt64(UInt8(ascii: "F")), let target = destination(for: path, in: folder)
        else { throw CloneTransferError.damagedBackup }
        if isFolder { return try CloneData.createPrivateDirectory(at: target) }

        var mode: UInt64 = 0o600
        if case .uint(_, let stored)? = header.field(forKey: ArchiveHeader.FieldKey("MOD")) { mode = stored & 0o700 | 0o600 }
        let descriptor = Darwin.open(target.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, mode_t(mode))
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let output = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        if case .blob(_, let size, _)? = header.field(forKey: ArchiveHeader.FieldKey("DAT")) {
            var remaining = size
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16)
            defer { buffer.deallocate() }
            while remaining > 0 {
                let chunk = UnsafeMutableRawBufferPointer(rebasing: buffer[0..<Int(min(UInt64(buffer.count), remaining))])
                try reading { try archive.readBlob(key: ArchiveHeader.FieldKey("DAT"), into: chunk) }
                try output.write(contentsOf: Data(bytesNoCopy: chunk.baseAddress!, count: chunk.count, deallocator: .none))
                remaining -= UInt64(chunk.count)
            }
        }
        try output.close()
        if case .timespec(_, let time)? = header.field(forKey: ArchiveHeader.FieldKey("MTM")) {
            let date = Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1e9)
            try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        }
    }
}
