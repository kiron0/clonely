import AppKit
import CoreText
import SwiftUI

package enum Palette {
    package static let window = dynamic(0xF3F6F5, 0x0A0D0D)
    package static let sheet = dynamic(0xF3F6F5, 0x171C1B)
    package static let card = dynamic(0xFFFFFF, 0x191E1E)
    package static let surface = dynamic(0xFFFFFF, 0x222928)
    package static let hover = dynamic(0xE7EEEB, 0x262E2C)
    package static let border = dynamic(0xDCE4E1, 0xFFFFFF, darkAlpha: 0.10)
    package static let borderStrong = dynamic(0xBFCAC6, 0xFFFFFF, darkAlpha: 0.22)
    package static let text = dynamic(0x0E1513, 0xF2F6F5)
    package static let muted = dynamic(0x3B4744, 0xCFD8D5)
    package static let faint = dynamic(0x5D6966, 0x9FABA7)
    package static let accent = dynamic(0x087A62, 0x5CE6C4)
    package static let accentSoft = dynamic(0xDAF4EC, 0x10362D)
    package static let danger = dynamic(0xB8233A, 0xFF8494)
    package static let dangerSoft = dynamic(0xFCE7EA, 0x36181D)
    package static let warning = dynamic(0x8A4B00, 0xF2B45D)
    package static let warningSoft = dynamic(0xFCF0DD, 0x2F2412)
    package static let shadow = dynamic(0x0E1513, 0x000000, lightAlpha: 0.06, darkAlpha: 0)
    package static let washMint = dynamic(0x7DE8CC, 0x1C7A66, lightAlpha: 0.20, darkAlpha: 0.20)
    package static let washSky = dynamic(0x9AD8F2, 0x155067, lightAlpha: 0.16, darkAlpha: 0.16)
    package static let segment = dynamic(0xFFFFFF, 0x37403E)
    package static let track = dynamic(0xE9EFED, 0x141918, lightAlpha: 0.9)
    package static let gridLine = dynamic(0x0E1513, 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.045)
    package static let dotMark = dynamic(0x0E1513, 0xFFFFFF, lightAlpha: 0.13, darkAlpha: 0.13)
    package static let iconIdle = dynamic(0x5F6B68, 0xC9D2CF)
    package static let iconDot = dynamic(0xFF5D8F, 0xFF5D8F)
    package static let brand = Color(nsColor: rgb(0x087A62))

    private static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
        func channel(_ shift: Int) -> CGFloat { CGFloat(UInt8(truncatingIfNeeded: hex >> shift)) / 255 }
        return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: alpha)
    }

    private static func dynamic(_ light: Int, _ dark: Int, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark, darkAlpha) : rgb(light, lightAlpha)
        })
    }
}

package enum Typeface {
    package enum Size: CGFloat {
        case caption = 12, small = 13, body = 14, title = 16, dialog = 18, page = 24, hero = 32
    }

    package static func display(_ size: Size) -> Font { font("Unbounded-Regular_Medium", size, .medium) }
    package static func body(_ size: Size = .body) -> Font { font("Onest-Regular", size, .regular) }
    package static func medium(_ size: Size = .body) -> Font { font("Onest-Medium", size, .medium) }
    package static func strong(_ size: Size = .body) -> Font { font("Onest-SemiBold", size, .semibold) }
    package static func data(_ size: Size = .caption) -> Font { font("JetBrainsMono-Regular", size, .regular) }

    static var entryFont: NSFont {
        NSFont(name: "Onest-Regular", size: Size.body.rawValue) ?? .systemFont(ofSize: Size.body.rawValue)
    }

    package static func register(from folder: URL?) {
        let bundled = folder.map(fontFiles) ?? []
        for file in bundled.isEmpty ? fontFiles(in: URL(fileURLWithPath: "Support/Fonts", isDirectory: true)) : bundled {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
        isAvailable = NSFont(name: "Onest-Regular", size: 12) != nil
    }

    private nonisolated(unsafe) static var isAvailable = false

    private static func font(_ name: String, _ size: Size, _ weight: Font.Weight) -> Font {
        isAvailable ? .custom(name, size: size.rawValue) : .system(size: size.rawValue, weight: weight)
    }
}

private func fontFiles(in folder: URL) -> [URL] {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "woff2" }
}

extension Text {
    package func heading(_ size: Typeface.Size) -> some View {
        font(Typeface.display(size))
            .kerning(size.rawValue >= Typeface.Size.page.rawValue ? size.rawValue * -0.02 : 0)
            .foregroundStyle(Palette.text)
    }
}

private struct CardModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background { shape.fill(Palette.card).shadow(color: Palette.shadow, radius: 1, y: 1) }
            .overlay { shape.strokeBorder(Palette.border) }
    }
}

extension View {
    package func card(radius: CGFloat = 16) -> some View { modifier(CardModifier(radius: radius)) }
}

package struct PillButtonStyle: ButtonStyle {
    package enum Kind { case primary, secondary, quiet, danger }

    let kind: Kind
    let isCompact: Bool
    let fillsWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isBehindDialog) private var isBehindDialog
    @State private var isHovered = false

    package init(kind: Kind, isCompact: Bool = false, fillsWidth: Bool = false) {
        self.kind = kind
        self.isCompact = isCompact
        self.fillsWidth = fillsWidth
    }

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(GlyphLabelStyle())
            .font(Typeface.medium(.small))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(foreground)
            .padding(.horizontal, isCompact ? 12 : 16)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: isCompact ? 30 : 36)
            .background { background }
            .contentShape(Capsule())
            .contentShape(.focusEffect, Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(kind == .primary && isHovered && isEnabled ? 0.05 : 0)
            .opacity(isEnabled || isBehindDialog ? (configuration.isPressed ? 0.72 : 1) : 0.42)
            .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        switch kind {
        case .primary: return .white
        case .secondary: return Palette.text
        case .quiet: return isHovered ? Palette.text : Palette.muted
        case .danger: return Palette.danger
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .primary:
            Capsule().fill(Palette.brand)
        case .secondary:
            Capsule().fill(isHovered ? Palette.hover : Palette.surface)
                .overlay { Capsule().strokeBorder(Palette.border) }
        case .quiet:
            Capsule().fill(isHovered ? Palette.hover : .clear)
        case .danger:
            Capsule().fill(Palette.dangerSoft).overlay { Capsule().strokeBorder(Palette.danger.opacity(isHovered ? 0.5 : 0)) }
        }
    }
}

package struct IconButtonStyle: ButtonStyle {
    @State private var isHovered = false

    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isHovered ? Palette.text : Palette.muted)
            .frame(width: 32, height: 32)
            .background { Circle().fill(isHovered ? Palette.hover : .clear) }
            .contentShape(Circle())
            .contentShape(.focusEffect, Circle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { isHovered = $0 }
    }
}

package struct RowButtonStyle: ButtonStyle {
    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .contentShape(Rectangle())
            .contentShape(.focusEffect, shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct RowHighlight: ViewModifier {
    let containerRadius: CGFloat
    let inset: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: max(4, containerRadius - inset), style: .continuous)
                    .fill(isHovered && isEnabled ? Palette.hover : .clear)
                    .padding(inset)
            }
            .onHover { isHovered = $0 }
    }
}

extension View {
    package func rowHighlight(in containerRadius: CGFloat = Corner.card, inset: CGFloat = 4) -> some View {
        modifier(RowHighlight(containerRadius: containerRadius, inset: inset))
    }
}

package enum Corner {
    package static let card: CGFloat = 16
    package static let control: CGFloat = 10
}

package struct TileButtonStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    package init(isSelected: Bool = false) { self.isSelected = isSelected }

    package func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .background { shape.fill(isSelected ? Palette.accentSoft : isHovered ? Palette.hover : .clear) }
            .overlay { shape.strokeBorder(isSelected ? Palette.accent : .clear, lineWidth: 1.5) }
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { isHovered = $0 }
    }
}

package struct PillToggleStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.prefersStillness) private var prefersStillness
    @Environment(\.isEnabled) private var isEnabled

    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? AnyShapeStyle(Palette.brand) : AnyShapeStyle(Palette.borderStrong))
                .frame(width: 44, height: 26)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.15), radius: 1, y: 1).padding(3)
                }
                .contentShape(Capsule())
                .contentShape(.focusEffect, Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .animation(systemReducesMotion || prefersStillness ? nil : .easeOut(duration: 0.16), value: configuration.isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

private struct BehindDialogKey: EnvironmentKey {
    static let defaultValue = false
}

private struct ContentWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1040
}

extension EnvironmentValues {
    package var isBehindDialog: Bool {
        get { self[BehindDialogKey.self] }
        set { self[BehindDialogKey.self] = newValue }
    }

    package var contentWidth: CGFloat {
        get { self[ContentWidthKey.self] }
        set { self[ContentWidthKey.self] = newValue }
    }
}

package enum Breakpoint {
    package static let sidebarRail: CGFloat = 860
    package static let singleColumn: CGFloat = 640
    package static let iconOnlyActions: CGFloat = 520
}
