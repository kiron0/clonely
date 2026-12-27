import ClonelyKit
import Foundation

struct NewCloneRequest: Identifiable {
    let id = UUID()
    let sourceURL: URL?
    let isFirst: Bool
}

struct CloneEdit {
    let clone: Clone
    let name: String
    let icon: ArtworkChoice
}

struct IconDraft: Equatable {
    enum Mode: Hashable {
        case retainImage, sourceArtwork, marked, importedImage
    }

    var mode: Mode
    var color: BadgeTint = .systemBlue
    var letter: String?
    var customURL: URL?

    func letter(for name: String, of sourceTitle: String) -> String {
        letter ?? CloneNaming.badgeLetter(name: name, sourceTitle: sourceTitle)
    }

    func choice(for name: String, of sourceTitle: String) -> ArtworkChoice? {
        switch mode {
        case .retainImage: return .reuseArtwork
        case .sourceArtwork: return .sourceArtwork
        case .marked: return .marked(color, letter: letter(for: name, of: sourceTitle))
        case .importedImage: return customURL.map(ArtworkChoice.importedImage)
        }
    }
}
