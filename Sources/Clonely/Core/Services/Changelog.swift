import Foundation

public struct ChangelogEntry: Identifiable, Sendable, Equatable {
    public struct ChangeItem: Sendable, Equatable {
        public let title, detail: String
    }

    public let version: String
    public let changes: [ChangeItem]
    public var id: String { version }
}

public enum Changelog {
    public static let history: [ChangelogEntry] = {
        let bundled = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
        let file = bundled ?? URL(fileURLWithPath: "CHANGELOG.md")
        return (try? String(contentsOf: file, encoding: .utf8)).map(readEntries) ?? []
    }()

    static func readEntries(_ changelog: String) -> [ChangelogEntry] {
        var history: [ChangelogEntry] = []
        var version: String?
        var changes: [ChangelogEntry.ChangeItem] = []
        func finish() {
            if let version, !changes.isEmpty { history.append(ChangelogEntry(version: version, changes: changes)) }
            changes = []
        }
        for line in changelog.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("## ") {
                finish()
                let heading = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                version = ReleaseTag.versionParts(heading) == nil ? nil : heading
            } else if line.hasPrefix("- **"), let end = line.range(of: "**:") {
                changes.append(.init(
                    title: String(line[line.index(line.startIndex, offsetBy: 4)..<end.lowerBound]),
                    detail: line[end.upperBound...].trimmingCharacters(in: .whitespaces)))
            }
        }
        finish()
        return history
    }

    static let lastReadReleaseKey = "whatsNew.lastSeenVersion"

    public static func entry(for label: String, in entries: [ChangelogEntry] = history) -> ChangelogEntry? {
        entries.first(where: { $0.id == label })
    }

    public static func consumeUnreadRelease(current label: String, defaults storage: UserDefaults = .standard,
                               hasClones existing: Bool, history entries: [ChangelogEntry] = history) -> ChangelogEntry? {
        guard ReleaseTag.versionParts(label) != nil else { return nil }
        let prior = storage.string(forKey: lastReadReleaseKey)
        if let prior, !ReleaseTag.supersedes(label, installed: prior) { return nil }
        storage.set(label, forKey: lastReadReleaseKey)
        let returning = existing || prior != nil || storage.object(forKey: "update.lastChecked") != nil
        return returning ? entry(for: label, in: entries) : nil
    }

    public static func joinedTitles(_ labels: [String]) -> String {
        var items = labels
        guard let end = items.popLast() else { return "" }
        return items.isEmpty ? end : items.joined(separator: ", ") + " and " + end
    }
}
