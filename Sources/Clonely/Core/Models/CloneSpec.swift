import Foundation

public struct CloneSpec: Equatable, Sendable {
    public let name, profileKey: String
    public let originalApp: SourceBundle

    public init(name title: String, profileKey key: String, originalApp source: SourceBundle) {
        (name, profileKey, originalApp) = (title, key, source)
    }
}

public enum ArtworkChoice: Sendable, Equatable {
    case reuseArtwork, sourceArtwork
    case importedImage(URL)
    case marked(BadgeTint, letter: String = "")
}

public enum BadgeTint: String, Identifiable, CaseIterable, Sendable {
    case systemRed = "red", systemOrange = "orange", systemYellow = "yellow"
    case systemGreen = "green", systemBlue = "blue", systemPurple = "purple", systemPink = "pink"

    public var id: Self { self }
}
