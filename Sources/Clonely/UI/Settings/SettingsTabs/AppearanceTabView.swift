import ClonelyUI
import SwiftUI

struct AppearanceTabView: View {
    @EnvironmentObject private var preferences: ConfigStore

    var body: some View {
        SettingsSection(title: "Theme") {
            VStack(alignment: .leading, spacing: 16) {
                Text(preferences.theme == .system ? "Follows your Mac\u{2019}s light or dark mode" : "Always \(preferences.theme.title.lowercased())")
                    .font(Typeface.body(.caption))
                    .foregroundStyle(Palette.muted)
                HStack(spacing: 12) {
                    ForEach(ThemeChoice.allCases) { theme in
                        Swatch(title: theme.title, isSelected: preferences.theme == theme) { preferences.theme = theme } preview: {
                            ThemePreview(theme: theme)
                        }
                    }
                }
            }
            .padding(20)
        }
        SettingsSection(title: "Background") {
            HStack(spacing: 12) {
                ForEach(CanvasPattern.allCases) { pattern in
                    Swatch(title: pattern.title, isSelected: preferences.canvas == pattern) { preferences.canvas = pattern } preview: {
                        CanvasBackground(pattern: pattern)
                    }
                }
            }
            .padding(20)
        }
        SettingsSection(title: "Motion") {
            SettingsToggle(title: "Reduce motion", detail: "Turns off small movements. Clonely also follows your Mac\u{2019}s own setting.",
                           isOn: $preferences.reducesMotion)
        }
    }
}

private struct ThemePreview: View {
    let theme: ThemeChoice

    var body: some View {
        switch theme {
        case .light: sample(.light)
        case .dark: sample(.dark)
        case .system:
            GeometryReader { geometry in
                sample(.light)
                sample(.dark).mask(alignment: .trailing) { Rectangle().frame(width: geometry.size.width / 2) }
            }
        }
    }

    private func sample(_ scheme: ColorScheme) -> some View {
        let isDark = scheme == .dark
        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4).fill(isDark ? Color(white: 0.17) : .white).frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(isDark ? Color(white: 0.75) : Color(white: 0.25)).frame(width: 34, height: 5)
                RoundedRectangle(cornerRadius: 5).fill(isDark ? Color(white: 0.17) : .white)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { isDark ? Color(red: 0.05, green: 0.08, blue: 0.075) : Color(red: 0.88, green: 0.94, blue: 0.92) }
    }
}
