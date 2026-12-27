import AppKit
import SwiftUI

package enum ThemeChoice: String, CaseIterable, Identifiable {
    case system, light, dark

    package var id: Self { self }

    package var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    package var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    package static func saved(in defaults: UserDefaults?, key: String) -> ThemeChoice {
        defaults?.string(forKey: key).flatMap(ThemeChoice.init) ?? .system
    }
}

package enum CanvasPattern: String, CaseIterable, Identifiable {
    case mist, grid, dots, plain

    package var id: Self { self }

    package var title: String { rawValue.capitalized }
}

package struct CanvasBackground: View {
    let pattern: CanvasPattern

    package init(pattern: CanvasPattern = .mist) { self.pattern = pattern }

    package var body: some View {
        GeometryReader { geometry in
            let reach = max(geometry.size.width, geometry.size.height)
            ZStack {
                Palette.window
                if pattern != .plain {
                    wash(Palette.washMint, at: UnitPoint(x: 0.10, y: 0.04), radius: reach * 0.42)
                    wash(Palette.washSky, at: UnitPoint(x: 0.72, y: 1.02), radius: reach * 0.46)
                }
                if pattern == .grid || pattern == .dots { marks }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func wash(_ color: Color, at center: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(colors: [color, color.opacity(0)], center: center, startRadius: 0, endRadius: radius)
    }

    private var marks: some View {
        Canvas { context, size in
            var path = Path()
            if pattern == .grid {
                for x in stride(from: 0, through: size.width, by: 32) {
                    path.addRect(CGRect(x: x, y: 0, width: 1, height: size.height))
                }
                for y in stride(from: 0, through: size.height, by: 32) {
                    path.addRect(CGRect(x: 0, y: y, width: size.width, height: 1))
                }
            } else {
                for x in stride(from: 10, through: size.width, by: 20) {
                    for y in stride(from: 10, through: size.height, by: 20) {
                        path.addEllipse(in: CGRect(x: x, y: y, width: 2, height: 2))
                    }
                }
            }
            context.fill(path, with: .color(pattern == .grid ? Palette.gridLine : Palette.dotMark))
        }
    }
}

private struct StillnessKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    package var prefersStillness: Bool {
        get { self[StillnessKey.self] }
        set { self[StillnessKey.self] = newValue }
    }
}

package struct SegmentedPicker<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var thumb
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.prefersStillness) private var prefersStillness

    package init(_ label: String, selection: Binding<Value>, options: [(value: Value, title: String)]) {
        self.label = label
        self.options = options
        _selection = selection
    }

    package var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(Typeface.medium(.small))
                        .foregroundStyle(isSelected ? Palette.text : Palette.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background {
                            if isSelected {
                                Capsule().fill(Palette.segment).shadow(color: Palette.shadow, radius: 1, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                        .contentShape(.focusEffect, Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background { Capsule().fill(Palette.track) }
        .overlay { Capsule().strokeBorder(Palette.border) }
        .animation(systemReducesMotion || prefersStillness ? nil : .easeOut(duration: 0.16), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
