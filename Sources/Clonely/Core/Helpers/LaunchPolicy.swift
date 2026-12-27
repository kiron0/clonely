import Foundation

public enum LaunchPolicy {
    public static func locateSource(registration preferred: URL?, savedPath saved: String, sourceID: String? = nil,
                                     fileExists exists: (String) -> Bool) -> URL? {
        let original = URL(fileURLWithPath: saved)
        if sourceID == DiscordLauncher.bundleID {
            return [original, preferred].compactMap { $0 }.first { exists($0.path) && DiscordLauncher.isInstalledOriginal($0) }
        }
        return [preferred, original].compactMap { $0 }.first { exists($0.path) }
    }

    public enum SourceDelta {
        case inSync, sourceNewer, sourceOlder, incomparable
        public var requiresRefresh: Bool { [.incomparable, .sourceNewer].contains(self) }
    }

    public enum StartupDecision {
        case openCopy, recreateCopy, confirmRollback, confirmOlderSource
    }

    public static func startupDecision(change: SourceDelta, missingExecutable missing: Bool, consented accepted: Bool) -> StartupDecision {
        switch (change, missing) {
        case (.sourceOlder, true): return .confirmOlderSource
        case (.sourceOlder, false): return accepted ? .openCopy : .confirmRollback
        case (.inSync, false): return .openCopy
        default: return .recreateCopy
        }
    }

    public static func rollbackReceipt(savedRelease before: String?, installed after: String?) -> String {
        [before, after].map { $0 ?? "?" }.joined(separator: " -> ")
    }

    public static func compareReleases(savedRelease old: String?, installed new: String?) -> SourceDelta {
        guard let old, let new, old != new else { return .inSync }
        if let a = BundleVersion(old), let b = BundleVersion(new) {
            if a == b { return .incomparable }
            return a < b ? .sourceNewer : .sourceOlder
        }
        guard let lhs = VersionFields(old).build, !lhs.isEmpty,
              let rhs = VersionFields(new).build, !rhs.isEmpty else { return .incomparable }
        switch NumericParts.compare(lhs, rhs) {
        case .orderedAscending: return .sourceNewer
        case .orderedDescending: return .sourceOlder
        case .orderedSame: return .incomparable
        }
    }
}
