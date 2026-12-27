import ClonelyUI
import SwiftUI

extension SettingsTab {
    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .clones: return "Clones"
        case .notifications: return "Notifications"
        case .privacy: return "Privacy & data"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Startup, the menu bar and windows. Changes save right away."
        case .appearance: return "How Clonely looks. The apps you clone keep their own look."
        case .clones: return "What happens when you make and use clones"
        case .notifications: return "What Clonely tells you about while its window is closed"
        case .privacy: return "Where your data lives, and tools to look after it"
        case .about: return "Version, updates, and who makes Clonely"
        }
    }

    var glyph: ClonelyGlyph.Name {
        switch self {
        case .general: return .settings
        case .appearance: return .appearance
        case .clones: return .clones
        case .notifications: return .bell
        case .privacy: return .shield
        case .about: return .about
        }
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Typeface.medium(.small))
            .foregroundStyle(Palette.muted)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SettingsSection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SectionLabel(text: title)
            }
            VStack(spacing: 0) { content }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        }
        .padding(.top, 8)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(Palette.border).frame(height: 1).padding(.horizontal, 20)
    }
}

struct SettingsRow<Control: View>: View {
    @Environment(\.contentWidth) private var contentWidth
    let title: String
    var detail: String?
    var stacksWhenNarrow = false
    var onLabelTap: (() -> Void)?
    @ViewBuilder let control: Control

    var body: some View {
        let isStacked = stacksWhenNarrow && contentWidth < Breakpoint.singleColumn
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typeface.medium(.body)).foregroundStyle(Palette.text)
                if let detail {
                    Text(detail).font(Typeface.body(.caption)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { onLabelTap?() }
            HStack(spacing: 8) { control }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(minHeight: 54)
    }
}

struct SettingsToggle: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail, onLabelTap: { isOn.toggle() }) {
            Toggle(title, isOn: $isOn).toggleStyle(PillToggleStyle()).labelsHidden()
        }
    }
}

struct Swatch<Preview: View>: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let preview: Preview

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            VStack(spacing: 8) {
                preview
                    .frame(maxWidth: .infinity)
                    .frame(height: 72)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(isSelected ? Palette.accent : Palette.border, lineWidth: isSelected ? 2 : 1) }
                Text(title)
                    .font(isSelected ? Typeface.strong(.small) : Typeface.medium(.small))
                    .foregroundStyle(isSelected ? Palette.text : Palette.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
