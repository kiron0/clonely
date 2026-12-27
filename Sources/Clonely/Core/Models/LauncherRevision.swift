public enum LauncherRevision {
    public static let current = "15"
}

public struct LauncherBatch: Equatable {
    public let readyProfiles, deferredProfiles: [Clone]

    public static func schedule(clones library: [Clone], installedRevision revision: String?,
                                excluding skipped: Set<String> = [], processIsActive busy: (Clone) -> Bool) -> Self {
        guard let revision else { return Self(readyProfiles: [], deferredProfiles: []) }
        let pending = library.filter {
            !skipped.contains($0.profileKey) && $0.bootstrapRevision != revision
        }
        let groups = Dictionary(grouping: pending, by: busy)
        return Self(readyProfiles: groups[false] ?? [], deferredProfiles: groups[true] ?? [])
    }
}
