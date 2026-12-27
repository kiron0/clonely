import Foundation

public struct KeptData: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey { case name, sourceID, date }

    static let filename = "kept-clone.json"

    public let name, sourceID: String
    let date: Date
    public private(set) var profileKey = ""

    private init(_ clone: Clone, date: Date) {
        (name, sourceID, self.date) = (clone.name, clone.sourceID, date)
    }

    public static func remember(_ clone: Clone, date: Date = Date()) throws {
        let folder = clone.browserData.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try JSONEncoder().encode(KeptData(clone, date: date)).write(to: folder.appending(path: filename), options: .atomic)
    }

    public static func available(userHome: String, clones: [Clone]) -> [KeptData] {
        CloneStore.leftoverData(userHome: userHome, clones: clones).compactMap { folder in
            read(in: folder)
        }.sorted { $0.date > $1.date }
    }

    static func read(in folder: URL) -> KeptData? {
        guard let data = try? Data(contentsOf: folder.appending(path: filename)),
              var kept = try? JSONDecoder().decode(KeptData.self, from: data) else { return nil }
        kept.profileKey = folder.lastPathComponent
        return kept
    }

    static func forget(_ clone: Clone) {
        try? FileManager.default.removeItem(at: clone.browserData.deletingLastPathComponent().appending(path: filename))
    }

    public func matches(name other: String, sourceID app: String?) -> Bool {
        sourceID == app && name.caseInsensitiveCompare(other) == .orderedSame
    }

    public func markReused(userHome: String) {
        try? FileManager.default.removeItem(at: CloneData.profileRoot(userHome).appending(path: profileKey).appending(path: Self.filename))
    }
}

public struct Leftovers: Equatable, Sendable {
    public let deletable, unclaimed: [URL]

    public static func find(userHome: String, clones: [Clone], isInUse: (String) -> Bool) -> Leftovers {
        let folders = CloneStore.leftoverData(userHome: userHome, clones: clones)
        let deletable = folders.filter { KeptData.read(in: $0) != nil && !isInUse($0.lastPathComponent) }
        return Leftovers(deletable: deletable, unclaimed: folders.filter { !deletable.contains($0) })
    }
}
