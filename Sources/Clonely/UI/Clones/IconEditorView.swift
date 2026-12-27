import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI
import UniformTypeIdentifiers

struct IconEditorView: View {
    @Binding var draft: IconDraft
    let name: String
    let sourceTitle: String
    let appPath: String?
    let currentPath: String?

    private var modes: [(IconDraft.Mode, String)] {
        let choices: [(IconDraft.Mode, String)] = [(.sourceArtwork, "Original"), (.marked, "Badge"), (.importedImage, "Image")]
        return currentPath == nil ? choices : [(.retainImage, "Current")] + choices
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(modes, id: \.0) { mode, title in option(mode, title) }
            }
            if draft.mode == .marked {
                HStack(spacing: 12) {
                    swatches
                    HStack(spacing: 8) {
                        Text("Letter").font(Typeface.body(.small)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                        LetterField(letter: letter)
                    }
                    .help("One letter, number or emoji. Leave it empty for a plain dot.")
                }
            }
            if draft.mode == .importedImage {
                Button(draft.customURL?.lastPathComponent ?? "Choose image\u{2026}", action: chooseImage)
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
            }
        }
    }

    private var letter: Binding<String> {
        Binding(get: { draft.letter(for: name, of: sourceTitle) }, set: { draft.letter = $0 })
    }

    private func option(_ mode: IconDraft.Mode, _ title: String) -> some View {
        var preview = draft
        preview.mode = mode
        return Button { select(mode) } label: {
            VStack(spacing: 6) {
                if mode == .importedImage, draft.customURL == nil {
                    ClonelyGlyph(name: .photo, size: 24)
                        .foregroundStyle(Palette.faint)
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                } else {
                    IconPreview(draft: preview, letter: letter.wrappedValue, appPath: appPath, currentPath: currentPath, size: 44)
                }
                Text(title).font(Typeface.medium(.caption)).foregroundStyle(Palette.text).lineLimit(1)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: 92)
        }
        .buttonStyle(TileButtonStyle(isSelected: draft.mode == mode))
        .accessibilityLabel("\(title) icon")
        .accessibilityAddTraits(draft.mode == mode ? .isSelected : [])
    }

    private var swatches: some View {
        HStack(spacing: 4) {
            ForEach(BadgeTint.allCases) { color in
                Button { draft.color = color } label: {
                    Circle()
                        .fill(Color(nsColor: ProfileArtwork.systemTint(color)))
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .overlay { if draft.color == color { Circle().strokeBorder(Palette.text, lineWidth: 1.5) } }
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(color.rawValue.capitalized)
                .accessibilityLabel(color.rawValue.capitalized)
                .accessibilityAddTraits(draft.color == color ? .isSelected : [])
            }
        }
    }

    private func select(_ mode: IconDraft.Mode) {
        draft.mode = mode
        if mode == .importedImage, draft.customURL == nil { chooseImage() }
    }

    private func chooseImage() {
        if let file = CloneFilePicker.select(types: [.png, .icns, .jpeg, .tiff]) { draft.customURL = file }
    }
}

struct IconPreview: View {
    @ObservedObject private var icons = AppIconStore.shared
    let draft: IconDraft
    let letter: String
    let appPath: String?
    let currentPath: String?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Image(systemName: "app.dashed")
                    .resizable()
                    .fontWeight(.ultraLight)
                    .foregroundStyle(Palette.faint)
                    .padding(size * 0.1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var image: NSImage? {
        switch draft.mode {
        case .retainImage: return currentPath.map(icons.icon)
        case .sourceArtwork: return appPath.map(icons.icon)
        case .marked: return appPath.map { icons.applyingBadge($0, color: draft.color, letter: letter) }
        case .importedImage: return draft.customURL.flatMap(icons.image) ?? appPath.map(icons.icon)
        }
    }
}
