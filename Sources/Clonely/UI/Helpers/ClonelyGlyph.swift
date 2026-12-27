import SwiftUI

package struct ClonelyGlyph: View {
    package enum Name {
        case overview, clones, running, settings, back, appearance, bell, shield, about
        case plus, search, sort, close, folder, photo, warning, check, power, more, eye, eyeOff, tick, forward
    }

    let name: Name
    let size: CGFloat
    let isActive: Bool
    @Environment(\.colorScheme) private var colorScheme

    package init(name: Name, size: CGFloat = 18, isActive: Bool = false) {
        self.name = name
        self.size = size
        self.isActive = isActive
    }

    private static let strokeWidth: CGFloat = 1.5

    private var fillOpacity: Double {
        guard colorScheme == .dark else { return isActive ? 0.26 : 0.24 }
        return isActive ? 0.32 : 0.2
    }

    package var body: some View {
        let drawing = GlyphDrawing(name)
        let scale = size / 24
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        ZStack {
            drawing.tone.applying(transform).fill().opacity(fillOpacity)
            drawing.line.applying(transform)
                .stroke(style: StrokeStyle(lineWidth: Self.strokeWidth, lineCap: .round, lineJoin: .round))
            drawing.dot.applying(transform).fill(Palette.iconDot)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct GlyphDrawing {
    var tone = Path()
    var line = Path()
    var dot = Path()

    init(_ name: ClonelyGlyph.Name) {
        switch name {
        case .overview:
            for origin in [CGPoint(x: 3.5, y: 3.5), CGPoint(x: 13, y: 3.5), CGPoint(x: 3.5, y: 13), CGPoint(x: 13, y: 13)] {
                line.addPath(Self.box(origin.x, origin.y, 7.5, 7.5, 2.2))
            }
            tone = Self.box(3.5, 13, 7.5, 7.5, 2.2)
            dot = Self.circle(16.75, 7.25, 1.8)
        case .clones:
            tone = Self.box(3.5, 8.5, 12, 12, 3.2)
            line = tone
            line.move(to: CGPoint(x: 8.5, y: 5.5))
            line.addQuadCurve(to: CGPoint(x: 11, y: 3.5), control: CGPoint(x: 8.7, y: 3.5))
            line.addLine(to: CGPoint(x: 17.3, y: 3.5))
            line.addQuadCurve(to: CGPoint(x: 20.5, y: 6.7), control: CGPoint(x: 20.5, y: 3.5))
            line.addLine(to: CGPoint(x: 20.5, y: 13))
            line.addQuadCurve(to: CGPoint(x: 18.5, y: 15.5), control: CGPoint(x: 20.5, y: 15.3))
            dot = Self.circle(9.5, 14.5, 1.8)
        case .running:
            tone = Self.box(3.5, 4, 17, 16, 4)
            line = tone
            line.addPath(Self.polyline([(9.6, 8.6), (15, 12), (9.6, 15.4)], closed: true))
            dot = Self.circle(19.2, 5.2, 1.6)
        case .settings:
            tone = Self.circle(16, 7, 2.6)
            tone.addPath(Self.circle(10, 17, 2.6))
            line = tone
            for (from, to, y) in [(4.0, 13.0, 7.0), (19, 20, 7), (4, 7, 17), (13, 20, 17)] {
                line.addPath(Self.polyline([(from, y), (to, y)]))
            }
            dot = Self.circle(16, 7, 1.1)
        case .back:
            line = Self.polyline([(19, 12), (5, 12)])
            line.addPath(Self.polyline([(11, 6), (5, 12), (11, 18)]))
        case .appearance:
            line = Self.circle(12, 12, 8.5)
            tone.addArc(center: CGPoint(x: 12, y: 12), radius: 8.5, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            tone.closeSubpath()
            line.addPath(Self.polyline([(12, 3.5), (12, 20.5)]))
            dot = Self.circle(16, 12, 1.7)
        case .bell:
            tone.move(to: CGPoint(x: 6, y: 16.5))
            tone.addLine(to: CGPoint(x: 6, y: 11))
            tone.addArc(center: CGPoint(x: 12, y: 11), radius: 6, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            tone.addLine(to: CGPoint(x: 18, y: 16.5))
            tone.addLine(to: CGPoint(x: 19.5, y: 18))
            tone.addLine(to: CGPoint(x: 4.5, y: 18))
            tone.closeSubpath()
            line = tone
            line.move(to: CGPoint(x: 10, y: 20.5))
            line.addQuadCurve(to: CGPoint(x: 14, y: 20.5), control: CGPoint(x: 12, y: 22.6))
            dot = Self.circle(17.5, 6, 1.8)
        case .shield:
            tone.move(to: CGPoint(x: 12, y: 3.5))
            tone.addLine(to: CGPoint(x: 19, y: 6.5))
            tone.addLine(to: CGPoint(x: 19, y: 11.5))
            tone.addCurve(to: CGPoint(x: 12, y: 20.5), control1: CGPoint(x: 19, y: 15.8), control2: CGPoint(x: 16, y: 19.1))
            tone.addCurve(to: CGPoint(x: 5, y: 11.5), control1: CGPoint(x: 8, y: 19.1), control2: CGPoint(x: 5, y: 15.8))
            tone.addLine(to: CGPoint(x: 5, y: 6.5))
            tone.closeSubpath()
            line = tone
            line.addPath(Self.polyline([(9, 12), (11.2, 14.2), (15.5, 9.9)]))
        case .about:
            tone = Self.circle(12, 12, 8.5)
            line = tone
            line.addPath(Self.polyline([(12, 11.5), (12, 16)]))
            dot = Self.circle(12, 8.2, 1.3)
        case .plus:
            line = Self.polyline([(5, 12), (19, 12)])
            line.addPath(Self.polyline([(12, 5), (12, 19)]))
        case .search:
            line = Self.circle(11, 11, 7.5)
            line.addPath(Self.polyline([(16.5, 16.5), (21, 21)]))
        case .sort:
            line = Self.polyline([(3, 16), (7, 20), (11, 16)])
            line.addPath(Self.polyline([(7, 20), (7, 4)]))
            line.addPath(Self.polyline([(13, 8), (17, 4), (21, 8)]))
            line.addPath(Self.polyline([(17, 4), (17, 20)]))
        case .close:
            line = Self.polyline([(6, 6), (18, 18)])
            line.addPath(Self.polyline([(18, 6), (6, 18)]))
        case .folder:
            line = Self.polyline([(3, 6.5), (3, 17.5), (4.5, 19.5), (19.5, 19.5), (21, 17.5), (21, 8.5), (19.5, 6.8),
                                  (12.2, 6.8), (9.6, 4), (4.5, 4)], closed: true)
        case .check:
            line = Self.circle(12, 12, 9)
            line.addPath(Self.polyline([(8, 12.4), (10.8, 15), (16, 9.4)]))
        case .tick:
            line = Self.polyline([(5, 12.5), (10, 17.5), (19, 7)])
        case .forward:
            line = Self.polyline([(9, 5.5), (15.5, 12), (9, 18.5)])
        case .power:
            line.addArc(center: CGPoint(x: 12, y: 13), radius: 8, startAngle: .degrees(-50), endAngle: .degrees(230), clockwise: false)
            line.addPath(Self.polyline([(12, 3), (12, 12)]))
        case .eye, .eyeOff:
            line.move(to: CGPoint(x: 2.5, y: 12))
            line.addCurve(to: CGPoint(x: 21.5, y: 12), control1: CGPoint(x: 6.5, y: 4), control2: CGPoint(x: 17.5, y: 4))
            line.addCurve(to: CGPoint(x: 2.5, y: 12), control1: CGPoint(x: 17.5, y: 20), control2: CGPoint(x: 6.5, y: 20))
            line.closeSubpath()
            line.addPath(Self.circle(12, 12, 3))
            if name == .eyeOff { line.addPath(Self.polyline([(4, 3.5), (20, 20.5)])) }
        case .more:
            for x in [5.0, 12.0, 19.0] { line.addPath(Self.circle(x, 12, 0.9)) }
        case .photo:
            line = Self.box(3, 3, 18, 18, 3)
            line.addPath(Self.circle(9, 9, 2))
            line.addPath(Self.polyline([(21, 15), (17, 11), (6.5, 21)]))
        case .warning:
            line = Self.polyline([(12, 3.5), (21.5, 20), (2.5, 20)], closed: true)
            line.addPath(Self.polyline([(12, 9.5), (12, 13.5)]))
            line.addPath(Self.polyline([(12, 16.8), (12.01, 16.8)]))
        }
    }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func polyline(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }
}

package struct GlyphLabelStyle: LabelStyle {
    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            configuration.title
        }
    }
}
