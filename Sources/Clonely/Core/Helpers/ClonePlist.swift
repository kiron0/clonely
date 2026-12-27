import Foundation

public enum ClonePlist {
    public static let bootstrapName = "clonely-launcher"
    public static let artworkFilename = "icon.icns"

    static func bundleMetadata(of location: URL) -> [String: Any]? {
        let file = location.appending(path: "Contents/Info.plist")
        guard let bytes = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil) as? [String: Any]
    }

    static func storedKey(of location: URL) -> String? {
        Self.bundleMetadata(of: location)?[ClonelyPlistKey.cloneSlug] as? String
    }

    public static func releaseLabel(of fields: [String: Any]) -> String? {
        let release = fields["CFBundleShortVersionString"] as? String
        let number = (fields["CFBundleVersion"] as? String).map { "(\($0))" }
        let components = [release, number].compactMap { $0 }
        return components.isEmpty ? nil : components.joined(separator: " ")
    }

    public static func releaseLabel(ofBundleAt location: URL) -> String? {
        bundleMetadata(of: location).flatMap(releaseLabel(of:))
    }

    public static func metadataForCopy(_ base: [String: Any], spec request: CloneSpec, icon design: CloneIcon = .importedImage,
                             iconStyle theme: String? = nil, bootstrapRevision revision: String? = nil) -> [String: Any] {
        typealias Key = ClonelyPlistKey
        let excluded = ["CFBundleDocumentTypes", "UTImportedTypeDeclarations", "UTExportedTypeDeclarations"]
        var result = base.filter { !excluded.contains($0.key) }
        if design != .sourceArtwork { result["CFBundleIconName"] = nil }
        let links = SchemeRegistry.registrations(in: base)
        result["CFBundleURLTypes"] = links.isEmpty ? nil : links
        let source = request.originalApp
        let identity: [String: String?] = [
            "CFBundleDisplayName": request.name, "CFBundleIdentifier": Key.cloneNamespace + request.profileKey,
            "CFBundleIconFile": artworkFilename, "CFBundleExecutable": bootstrapName,
            Key.sourcePath: source.url.path, Key.sourceBinary: source.executable, Key.sourceID: source.applicationID,
            Key.cloneName: request.name, Key.cloneSlug: request.profileKey, Key.icon: design.recipeString, Key.iconStyle: theme,
            Key.copiedRelease: releaseLabel(of: base), Key.bootstrapRevision: revision
        ]
        for (field, value) in identity { result[field] = value }
        return result
    }
}
