import ClonelyKit
import ClonelyUI
import SwiftUI

struct MenuEntry {
    enum Role {
        case action, divider
        case choice(isSelected: Bool)
        case submenu([MenuEntry])
    }

    var title = ""
    var role = Role.action
    var isDanger = false
    var isEnabled = true
    var perform: () -> Void = {}

    static let divider = MenuEntry(role: .divider, isEnabled: false)

    static func action(_ title: String, isDanger: Bool = false, isEnabled: Bool = true, perform: @escaping () -> Void) -> MenuEntry {
        MenuEntry(title: title, isDanger: isDanger, isEnabled: isEnabled, perform: perform)
    }

    static func choice(_ title: String, isSelected: Bool, perform: @escaping () -> Void) -> MenuEntry {
        MenuEntry(title: title, role: .choice(isSelected: isSelected), perform: perform)
    }

    static func submenu(_ title: String, _ entries: [MenuEntry]) -> MenuEntry {
        MenuEntry(title: title, role: .submenu(entries))
    }

    var isDivider: Bool {
        if case .divider = role { return true }
        return false
    }

    var isSelected: Bool {
        if case .choice(let isSelected) = role { return isSelected }
        return false
    }

    var submenu: [MenuEntry]? {
        if case .submenu(let entries) = role { return entries }
        return nil
    }
}

struct MenuRowContent: View {
    let entry: MenuEntry
    let showsMarks: Bool
    let isHighlighted: Bool

    private var ink: Color {
        guard entry.isEnabled else { return Palette.faint.opacity(0.6) }
        return entry.isDanger ? Palette.danger : Palette.text
    }

    var body: some View {
        HStack(spacing: 8) {
            if showsMarks {
                ClonelyGlyph(name: .tick, size: 16)
                    .foregroundStyle(Palette.accent)
                    .opacity(entry.isSelected ? 1 : 0)
            }
            Text(entry.title).font(Typeface.body(.small)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: entry.submenu == nil ? 0 : 16)
            if entry.submenu != nil { ClonelyGlyph(name: .forward, size: 14).foregroundStyle(Palette.faint) }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHighlighted ? (entry.isDanger ? Palette.dangerSoft : Palette.hover) : .clear)
        }
    }
}
