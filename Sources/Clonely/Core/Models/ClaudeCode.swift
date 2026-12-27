import Foundation

public enum ClaudeCode {
    static let bundleID = "com.anthropic.claudefordesktop"
    static let folderName = "claude-config"

    private static let firstSeparateRevision = 13
    private static let signInFile = ".credentials.json"
    private static let stateFile = ".claude.json"

    static func environment(in root: URL) -> [String: String] {
        ["CLAUDE_CONFIG_DIR": root.appending(path: folderName).path]
    }

    public static func carryOver(to clone: Clone, userHome home: String) throws -> URL? {
        let root = clone.browserData.deletingLastPathComponent()
        let destination = root.appending(path: folderName)
        let shared = URL(fileURLWithPath: home, isDirectory: true).appending(path: ".claude").resolvingSymlinksInPath()
        let files = FileManager.default
        guard clone.sourceID == bundleID, clone.bootstrapRevision.flatMap(Int.init) ?? 0 < firstSeparateRevision,
              files.fileExists(atPath: clone.browserData.path), files.fileExists(atPath: shared.path),
              !files.fileExists(atPath: destination.path) else { return nil }
        let draft = root.appending(path: ".\(folderName)-\(UUID().uuidString)")
        do {
            try copy(shared, to: draft, userHome: home, finalFolder: destination)
            try files.moveItem(at: draft, to: destination)
        } catch {
            try? files.removeItem(at: draft)
            throw error
        }
        return destination
    }

    private static func copy(_ shared: URL, to draft: URL, userHome home: String, finalFolder: URL) throws {
        let files = FileManager.default
        if clonefile(shared.path, draft.path, UInt32(CLONE_NOFOLLOW)) != 0 { try files.copyItem(at: shared, to: draft) }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: draft.path)
        try replaceOutsideLinks(in: draft, copiedFrom: shared)
        let signIn = draft.appending(path: signInFile)
        if files.fileExists(atPath: signIn.path) { try files.removeItem(at: signIn) }
        try copyState(from: URL(fileURLWithPath: home).appending(path: stateFile), to: draft.appending(path: stateFile))
        try movePluginPaths(in: draft.appending(path: "plugins"), from: home + "/.claude/", to: finalFolder.path + "/")
    }

    private static func replaceOutsideLinks(in draft: URL, copiedFrom shared: URL) throws {
        let files = FileManager.default
        for case let path as String in files.enumerator(atPath: draft.path) ?? .init() {
            let link = draft.appending(path: path)
            guard let target = try? files.destinationOfSymbolicLink(atPath: link.path) else { continue }
            let source = shared.appending(path: path)
            let resolved = URL(fileURLWithPath: target, relativeTo: source.deletingLastPathComponent()).standardizedFileURL
            let staysInside = !target.hasPrefix("/") && resolved.path.hasPrefix(shared.standardizedFileURL.path + "/")
            if staysInside { continue }
            try files.removeItem(at: link)
            let original = source.resolvingSymlinksInPath()
            if files.fileExists(atPath: original.path) { try files.copyItem(at: original, to: link) }
        }
    }

    private static func copyState(from source: URL, to destination: URL) throws {
        let files = FileManager.default
        let file = files.fileExists(atPath: source.path) ? source : destination
        guard let data = try? Data(contentsOf: file),
              var state = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        state["oauthAccount"] = nil
        try JSONSerialization.data(withJSONObject: state).write(to: destination, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }

    private static func movePluginPaths(in folder: URL, from old: String, to new: String) throws {
        let entries = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in entries where file.pathExtension == "json" {
            guard let text = try? String(contentsOf: file, encoding: .utf8), text.contains(old) else { continue }
            try text.replacingOccurrences(of: old, with: new).write(to: file, atomically: true, encoding: .utf8)
        }
    }
}
