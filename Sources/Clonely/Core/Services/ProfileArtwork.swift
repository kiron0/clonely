import AppKit

public enum ArtworkError: PlainError {
    case invalidPicture(URL)
    case conversionError

    public var explanation: String {
        switch self {
        case .invalidPicture: return "That picture couldn\u{2019}t be opened. Choose a PNG or JPEG image instead."
        case .conversionError: return "The icon couldn\u{2019}t be made. Choose another icon, then try again."
        }
    }
}

public enum ProfileArtwork {
    public static func systemTint(_ tint: BadgeTint) -> NSColor {
        let palette: [BadgeTint: NSColor] = [
            .systemOrange: .systemOrange, .systemYellow: .systemYellow, .systemRed: .systemRed, .systemPink: .systemPink,
            .systemGreen: .systemGreen, .systemBlue: .systemBlue, .systemPurple: .systemPurple
        ]
        return palette[tint] ?? .systemBlue
    }

    public static func scaledArtwork(_ source: NSImage, side length: CGFloat = 1024) -> NSImage {
        let size = NSSize(width: length, height: length)
        return canvas(size: size, source: source) {}
    }

    private static func canvas(size: NSSize, source: NSImage, decorate: () -> Void) -> NSImage {
        let output = NSImage(size: size)
        output.lockFocus()
        defer { output.unlockFocus() }
        let area = NSRect(origin: .zero, size: size)
        source.draw(in: area, from: .zero, operation: .copy, fraction: 1, respectFlipped: false,
                    hints: [.interpolation: NSImageInterpolation.high.rawValue])
        decorate()
        return output
    }

    public static func applyingBadge(_ base: NSImage, color tint: BadgeTint, letter text: String = "") -> NSImage {
        let extent = base.size.width > 0 ? base.size : NSSize(width: 512, height: 512)
        return canvas(size: extent, source: base) {
            let frame = badgeFrame(in: extent, hasLetter: !text.isEmpty)
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.setFillColor(systemTint(tint).cgColor)
            context.fillEllipse(in: frame)
            context.setStrokeColor(NSColor.white.cgColor)
            context.setLineWidth(extent.width / 50)
            context.strokeEllipse(in: frame)
            if !text.isEmpty { paintLetter(text, in: frame, on: tint) }
        }
    }

    static func badgeFrame(in size: NSSize, hasLetter: Bool) -> NSRect {
        let bodyInset = size.width * 100 / 1024
        let gap = size.width * 0.035
        let diameter = size.width * (hasLetter ? 0.36 : 0.26)
        return NSRect(x: size.width - bodyInset - gap - diameter, y: bodyInset + gap, width: diameter, height: diameter)
    }

    static func plainBadgeColor(in icon: NSImage) -> BadgeTint? {
        let side = 256
        guard let image = rasterize(icon, side: side) else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: image)
        let edge = CGFloat(side)
        let earlier = NSRect(x: edge * 0.58, y: edge * 0.04, width: edge * 0.38, height: edge * 0.38)
        return [earlier, badgeFrame(in: NSSize(width: edge, height: edge), hasLetter: false)]
            .lazy.compactMap { badgeColor(in: bitmap, circle: $0) }.first
    }

    private static func badgeColor(in bitmap: NSBitmapImageRep, circle: NSRect) -> BadgeTint? {
        func samples(at share: CGFloat) -> [[CGFloat]] {
            (0..<8).compactMap { step in
                let angle = CGFloat(step) * .pi / 4, reach = circle.width / 2 * share
                return bitmap.colorAt(x: Int(circle.midX + cos(angle) * reach),
                                      y: bitmap.pixelsHigh - 1 - Int(circle.midY + sin(angle) * reach))?.usingColorSpace(.sRGB)
                    .map { [$0.redComponent, $0.greenComponent, $0.blueComponent, $0.alphaComponent] }
            }
        }
        let fill = samples(at: 0) + samples(at: 0.4) + samples(at: 0.8)
        let ring = samples(at: 1).filter { $0.allSatisfy { $0 > 0.8 } }
        guard fill.count == 24, ring.count >= 6 else { return nil }
        let shades = BadgeTint.allCases.flatMap { color in
            [NSAppearance.Name.aqua, .darkAqua].compactMap { shade(of: color, in: $0).map { (color: color, shade: $0) } }
        }
        return closest(to: fill, among: shades)
    }

    private static func shade(of color: BadgeTint, in appearance: NSAppearance.Name) -> [CGFloat]? {
        var shade: [CGFloat]?
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            shade = systemTint(color).usingColorSpace(.sRGB).map { [$0.redComponent, $0.greenComponent, $0.blueComponent, 1] }
        }
        return shade
    }

    static func closest(to samples: [[CGFloat]], among shades: [(color: BadgeTint, shade: [CGFloat])]) -> BadgeTint? {
        let ranked = shades.map { candidate in
            (color: candidate.color,
             distance: samples.map { zip($0, candidate.shade).map { abs($0 - $1) }.max() ?? 1 }.max() ?? 1)
        }
        return ranked.filter { $0.distance < 0.09 }.min { $0.distance < $1.distance }?.color
    }

    static func needsDarkLetter(on color: BadgeTint) -> Bool {
        [.systemYellow, .systemOrange, .systemGreen].contains(color)
    }

    private static func paintLetter(_ letter: String, in circle: NSRect, on color: BadgeTint) {
        let base = NSFont.systemFont(ofSize: circle.height * 0.66, weight: .bold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: base.pointSize) } ?? base
        let ink = needsDarkLetter(on: color) ? NSColor(white: 0.08, alpha: 1) : NSColor.white
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: ink]))
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.textPosition = .zero
        let bounds = CTLineGetImageBounds(line, context)
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = min(1, circle.width * 0.66 / max(bounds.width, bounds.height))
        context.saveGState()
        context.translateBy(x: circle.midX - bounds.midX * scale, y: circle.midY - bounds.midY * scale)
        context.scaleBy(x: scale, y: scale)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    public static func readArtwork(at path: URL) throws -> NSImage {
        if let picture = NSImage(contentsOf: path), picture.size.width > 0, picture.isValid { return picture }
        throw ArtworkError.invalidPicture(path)
    }

    public static func exportIcon(_ source: NSImage, to destination: URL) throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appending(path: UUID().uuidString + ".iconset")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: folder) }
        var cache = [Int: Data]()
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = scale * points
                if cache[pixels] == nil, let bitmap = rasterize(source, side: pixels) {
                    cache[pixels] = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:])
                }
                guard let bytes = cache[pixels] else { throw ArtworkError.conversionError }
                let suffix = scale == 2 ? "@2x.png" : ".png"
                try bytes.write(to: folder.appending(path: "icon_\(points)x\(points)" + suffix))
            }
        }
        let conversion = try SystemTool("/usr/bin/iconutil", arguments: ["--convert", "icns", folder.path, "-o", destination.path])
        if conversion.status != 0 || !manager.fileExists(atPath: destination.path) { throw ArtworkError.conversionError }
    }

    private static func rasterize(_ source: NSImage, side length: Int) -> CGImage? {
        guard let raster = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: length, pixelsHigh: length,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32),
              let drawing = NSGraphicsContext(bitmapImageRep: raster) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = drawing
        drawing.imageInterpolation = .high
        source.draw(in: NSRect(origin: .zero, size: raster.size))
        return raster.cgImage
    }
}
