import Foundation

public struct LaunchManifest: Equatable {
    public let profileKey, name: String
    public let sourcePath, sourceID: String
    public let copiedRelease, bootstrapRevision, sourceBinary: String?

    public init(sourceID identifier: String, sourcePath location: String,
                sourceBinary binary: String? = nil, profileKey key: String, name label: String? = nil,
                copiedRelease release: String? = nil, bootstrapRevision revision: String? = nil) {
        profileKey = key
        name = label ?? key
        sourceID = identifier
        sourcePath = location
        sourceBinary = binary
        copiedRelease = release
        bootstrapRevision = revision
    }

    public static func read(at location: URL) -> Self? {
        ClonePlist.bundleMetadata(of: location).flatMap(Self.init(metadata:))
    }

    public init?(metadata fields: [String: Any]) {
        typealias Key = ClonelyPlistKey
        let strings = fields.compactMapValues { $0 as? String }
        guard let id = strings[Key.sourceID], let source = strings[Key.sourcePath],
              let key = strings[Key.cloneSlug], CloneStore.acceptsProfileKey(key) else { return nil }
        self.init(sourceID: id, sourcePath: source, sourceBinary: strings[Key.sourceBinary],
                  profileKey: key, name: strings[Key.cloneName], copiedRelease: strings[Key.copiedRelease],
                  bootstrapRevision: strings[Key.bootstrapRevision])
    }
}
