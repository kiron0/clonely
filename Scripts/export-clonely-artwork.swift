import AppKit
import SwiftUI
import UniformTypeIdentifiers

let canvas: CGFloat = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func artworkColor(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    func channel(_ shift: Int) -> CGFloat { CGFloat(UInt8(truncatingIfNeeded: hex >> shift)) / 255 }
    return CGColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: alpha)
}

func gradient(_ top: CGColor, _ bottom: CGColor) -> CGGradient {
    CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
}

struct TwoTiles {
    let front: CGRect
    let back: CGRect
    let gap: CGFloat
    let dot: CGRect

    static let detailed = TwoTiles(
        front: CGRect(x: 390, y: 246, width: 392, height: 392),
        back: CGRect(x: 242, y: 386, width: 392, height: 392),
        gap: 32,
        dot: CGRect(x: 618, y: 294, width: 116, height: 116))

    static let simplified = TwoTiles(
        front: CGRect(x: 384, y: 192, width: 448, height: 448),
        back: CGRect(x: 192, y: 384, width: 448, height: 448),
        gap: 56,
        dot: CGRect(x: 640, y: 256, width: 128, height: 128))
}

func tile(_ frame: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: frame).cgPath
}

func grown(_ path: CGPath, by gap: CGFloat) -> CGPath {
    path.union(path.copy(strokingWithWidth: gap * 2, lineCap: .round, lineJoin: .round, miterLimit: 10))
}

func fill(_ path: CGPath, top: Int, bottom: Int, in context: CGContext) {
    let bounds = path.boundingBox
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(
        gradient(artworkColor(top), artworkColor(bottom)),
        start: CGPoint(x: bounds.midX, y: bounds.maxY),
        end: CGPoint(x: bounds.midX, y: bounds.minY),
        options: [])
    context.restoreGState()
}

struct Shades {
    let top: Int
    let bottom: Int

    var fill: [String: Any] { ["linear-gradient": [Self.name(top), Self.name(bottom)]] }

    private static func name(_ hex: Int) -> String {
        let parts = [hex >> 16, hex >> 8, hex].map { String(format: "%.5f", Double($0 & 0xFF) / 255) }
        return "srgb:\(parts.joined(separator: ",")),1.00000"
    }
}

struct IconColors {
    let plate: Shades
    let back: Shades
    let front: Shades
    let dot: Shades

    static let light = IconColors(
        plate: Shades(top: 0x8DF3DA, bottom: 0x35CFAB),
        back: Shades(top: 0x0E5A49, bottom: 0x083C31),
        front: Shades(top: 0xFFFFFF, bottom: 0xF0F7F5),
        dot: Shades(top: 0xFF7BA4, bottom: 0xFF4C82))

    static let dark = IconColors(
        plate: Shades(top: 0x12463A, bottom: 0x082219),
        back: Shades(top: 0x7FF2D6, bottom: 0x3FD3B0),
        front: light.front,
        dot: light.dot)

    static let tinted = IconColors(
        plate: Shades(top: 0x2E2E2E, bottom: 0x141414),
        back: Shades(top: 0xA0A0A0, bottom: 0x808080),
        front: Shades(top: 0xFFFFFF, bottom: 0xF0F0F0),
        dot: Shades(top: 0x4A4A4A, bottom: 0x4A4A4A))
}

func fill(_ path: CGPath, _ shades: Shades, in context: CGContext) {
    fill(path, top: shades.top, bottom: shades.bottom, in: context)
}

func drawPlate(_ shades: Shades, in context: CGContext) {
    let plate = tile(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 186)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: artworkColor(0x000000, 0.30))
    context.addPath(plate)
    context.setFillColor(artworkColor(shades.bottom))
    context.fillPath()
    context.restoreGState()
    fill(plate, shades, in: context)
}

func drawTiles(_ tiles: TwoTiles, _ colors: IconColors, in context: CGContext) {
    let front = tile(tiles.front, radius: tiles.front.width * 0.255)
    let back = tile(tiles.back, radius: tiles.back.width * 0.255)
    fill(back.subtracting(grown(front, by: tiles.gap)), colors.back, in: context)
    fill(front, colors.front, in: context)
    fill(CGPath(ellipseIn: tiles.dot, transform: nil), colors.dot, in: context)
}

func makeContext(side: Int) -> CGContext {
    CGContext(
        data: nil, width: side, height: side,
        bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func render(_ tiles: TwoTiles, _ colors: IconColors = .light) -> CGImage {
    let context = makeContext(side: Int(canvas))
    drawPlate(colors.plate, in: context)
    drawTiles(tiles, colors, in: context)
    return context.makeImage()!
}

func saveRaster(_ image: CGImage, side: Int, to url: URL) {
    let context = makeContext(side: side)
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(url.path)") }
}

func fittedToPlate(_ path: CGPath) -> CGPath {
    let scale = canvas / 824
    var transform = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: -100 * scale, ty: 924 * scale)
    return path.copy(using: &transform)!
}

func svg(_ path: CGPath) -> String {
    var commands: [String] = []
    fittedToPlate(path).applyWithBlock { element in
        let kinds: [CGPathElementType: (letter: String, count: Int)] = [
            .moveToPoint: ("M", 1), .addLineToPoint: ("L", 1), .addQuadCurveToPoint: ("Q", 2),
            .addCurveToPoint: ("C", 3), .closeSubpath: ("Z", 0),
        ]
        let kind = kinds[element.pointee.type]!
        let points = (0..<kind.count).map { index in
            let point = element.pointee.points[index]
            return String(format: "%.2f %.2f", point.x, point.y)
        }
        commands.append(kind.letter + points.joined(separator: " "))
    }
    return """
        <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><path d="\(commands.joined(separator: " "))"/></svg>

        """
}

func fills(_ part: KeyPath<IconColors, Shades>) -> [[String: Any]] {
    [
        ["value": IconColors.light[keyPath: part].fill],
        ["appearance": "dark", "value": IconColors.dark[keyPath: part].fill],
        ["appearance": "tinted", "value": IconColors.tinted[keyPath: part].fill],
    ]
}

func layer(_ name: String, _ fills: [[String: Any]]) -> [String: Any] {
    ["name": name, "image-name": "\(name).svg", "glass": false, "fill-specializations": fills]
}

func writeAdaptiveIcon(to document: URL) throws {
    let tiles = TwoTiles.detailed
    let front = tile(tiles.front, radius: tiles.front.width * 0.255)
    let back = tile(tiles.back, radius: tiles.back.width * 0.255).subtracting(grown(front, by: tiles.gap))
    let assets = document.appendingPathComponent("Assets")
    try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
    for (name, path) in [("dot", CGPath(ellipseIn: tiles.dot, transform: nil)), ("front", front), ("back", back)] {
        try svg(path).write(to: assets.appendingPathComponent("\(name).svg"), atomically: true, encoding: .utf8)
    }
    let manifest: [String: Any] = [
        "fill-specializations": fills(\.plate),
        "groups": [[
            "layers": [layer("dot", fills(\.dot)), layer("front", fills(\.front)), layer("back", fills(\.back))],
            "shadow": ["kind": "none", "opacity": 0.5],
            "specular": false,
            "translucency": ["enabled": false, "value": 0.5],
        ]],
        "supported-platforms": ["squares": ["macOS"]],
    ]
    try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        .write(to: document.appendingPathComponent("icon.json"))
}

func writeLogo(to imageSet: URL) throws {
    try FileManager.default.createDirectory(at: imageSet, withIntermediateDirectories: true)
    var images: [[String: Any]] = []
    for (name, colors) in [("light", IconColors.light), ("dark", IconColors.dark)] {
        let picture = render(.detailed, colors)
        for scale in [1, 2] {
            let file = "\(name)@\(scale)x.png"
            saveRaster(picture, side: 128 * scale, to: imageSet.appendingPathComponent(file))
            var entry: [String: Any] = ["filename": file, "idiom": "universal", "scale": "\(scale)x"]
            if name == "dark" { entry["appearances"] = [["appearance": "luminosity", "value": "dark"]] }
            images.append(entry)
        }
    }
    let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
        .write(to: imageSet.appendingPathComponent("Contents.json"))
}

let files = FileManager.default
let icons = URL(fileURLWithPath: files.currentDirectoryPath).appendingPathComponent("Support/Icons")
let iconset = files.temporaryDirectory.appendingPathComponent("Clonely-\(UUID().uuidString).iconset")
defer { try? files.removeItem(at: iconset) }
try! files.createDirectory(at: iconset, withIntermediateDirectories: true)

let detailed = render(.detailed)
let simplified = render(.simplified)

func artwork(side: Int) -> CGImage {
    side <= 32 ? simplified : detailed
}

for base in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let pixels = base * factor
        let suffix = factor == 1 ? ".png" : "@2x.png"
        let file = iconset.appending(path: "icon_\(base)x\(base)" + suffix)
        saveRaster(artwork(side: pixels), side: pixels, to: file)
    }
}

let destination = icons.appending(path: "AppIcon.icns")
let conversion = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"),
                                 arguments: ["--convert", "icns", iconset.path, "-o", destination.path])
conversion.waitUntilExit()
if conversion.terminationStatus != 0 { fatalError("Could not assemble AppIcon.icns") }
saveRaster(detailed, side: 256, to: icons.appendingPathComponent("icon_256x256.png"))
try! writeAdaptiveIcon(to: icons.appendingPathComponent("AppIcon.icon"))
try! writeLogo(to: icons.deletingLastPathComponent().appendingPathComponent("Assets.xcassets/Logo.imageset"))
print("Wrote Support/Icons and the logo")
