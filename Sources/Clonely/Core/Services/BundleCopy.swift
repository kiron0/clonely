import Foundation

public enum BundleCopyError: PlainError {
    case copyPathTaken(String)
    case unusualLayout(String)

    public var explanation: String {
        switch self {
        case .copyPathTaken:
            return "Another clone is still being made. Wait a moment, then try again."
        case .unusualLayout(let name):
            return "\(name) is put together in an unusual way, so Clonely left it alone. Download it again, then try again."
        }
    }
}

public enum BundleCopy {
    private static let quarantine = "com.apple.quarantine"
    private static let files = FileManager.default

    public static func replicate(_ input: URL, to output: URL) throws {
        try replicate(input, to: output, sharingBlocks: true)
    }

    static func replicate(_ input: URL, to output: URL, sharingBlocks useAPFS: Bool) throws {
        guard !files.fileExists(atPath: output.path) else { throw BundleCopyError.copyPathTaken(output.path) }
        let origin = input.resolvingSymlinksInPath()
        let copied = useAPFS && clonefile(origin.path, output.path, UInt32(CLONE_NOFOLLOW)) == 0
        if !copied { try files.copyItem(at: origin, to: output) }
        let paths = ["Contents", "Contents/MacOS", "Contents/Frameworks", "Contents/Info.plist", "Contents/Resources"]
        let checks = [(origin, output)] + paths.map { (origin.appending(path: $0), output.appending(path: $0)) }
        guard checks.allSatisfy({ independent($0.0, $0.1) }) else {
            try? files.removeItem(at: output)
            throw BundleCopyError.unusualLayout(origin.deletingPathExtension().lastPathComponent)
        }
    }

    private static func independent(_ original: URL, _ replica: URL) -> Bool {
        var copy = stat()
        guard lstat(replica.path, &copy) == 0 else { return errno == ENOENT }
        if (copy.st_mode & S_IFMT) == S_IFLNK { return false }
        var input = stat()
        guard lstat(original.path, &input) == 0 else { return false }
        return (copy.st_dev, copy.st_ino) != (input.st_dev, input.st_ino)
    }

    public static func clearCopyAttributes(at copy: URL) {
        func clear(_ path: URL) { removexattr(path.path, quarantine, XATTR_NOFOLLOW) }
        clear(copy)
        files.enumerator(at: copy, includingPropertiesForKeys: [])?.forEach { entry in
            if let item = entry as? URL { clear(item) }
        }
    }

    static func awaitsFirstOpen(quarantine record: String) -> Bool {
        let prefix = record.prefix { $0 != ";" }
        return UInt32(prefix, radix: 16).map { ($0 & 64) == 0 } ?? false
    }

    static func awaitsFirstOpen(_ source: URL) -> Bool {
        let count = getxattr(source.path, quarantine, nil, 0, 0, 0)
        guard (1...65536).contains(count) else { return false }
        var bytes = Data(count: count)
        let read = bytes.withUnsafeMutableBytes { getxattr(source.path, quarantine, $0.baseAddress, count, 0, 0) }
        return read == count && awaitsFirstOpen(quarantine: String(decoding: bytes, as: UTF8.self))
    }

    public static func standaloneExecutables(in directory: URL) -> [URL] {
        let entries = try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        return (entries ?? []).compactMap { path -> URL? in
            let properties = try? path.resourceValues(forKeys: [.isRegularFileKey])
            return properties?.isRegularFile == true ? path : nil
        }.sorted(by: { $0.path < $1.path })
    }
}
