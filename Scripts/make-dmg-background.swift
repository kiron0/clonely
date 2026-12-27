import AppKit
import CoreText

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let fonts = root.appendingPathComponent("Support/Fonts")
for file in try FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil) where file.pathExtension == "woff2" {
    CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
}

func font(_ name: String, _ size: CGFloat) -> NSFont {
    guard let font = NSFont(name: name, size: size) else { fatalError("Missing font \(name)") }
    return font
}

func artworkColor(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    func channel(_ shift: Int) -> CGFloat { CGFloat(UInt8(truncatingIfNeeded: hex >> shift)) / 255 }
    return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: alpha)
}

func centered(_ text: String, font: NSFont, color: NSColor, kern: CGFloat, below top: CGFloat) {
    let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: kern])
    line.draw(at: fromTop((windowWidth - line.size().width) / 2, top))
}

func wash(_ hex: Int, _ alpha: CGFloat, at center: NSPoint, radius: CGFloat) {
    NSGradient(starting: artworkColor(hex, alpha), ending: artworkColor(hex, 0))!
        .draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
}

let windowWidth: CGFloat = 680
let size = NSSize(width: 1600, height: 1000)

func fromTop(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
    NSPoint(x: x, y: size.height - y)
}

func paintBackground() {
    artworkColor(0xF3F6F5).setFill()
    NSRect(origin: .zero, size: size).fill()
    wash(0x7DE8CC, 0.45, at: fromTop(40, 10), radius: 320)
    wash(0xFFD9B8, 0.40, at: fromTop(670, 40), radius: 280)
    wash(0x9AD8F2, 0.38, at: fromTop(490, 420), radius: 320)

    centered("Clonely", font: font("Unbounded-Regular_SemiBold", 32), color: artworkColor(0x0E1513), kern: -0.8, below: 88)
    centered("Drag Clonely onto Applications to install", font: font("Onest-Regular", 15), color: artworkColor(0x3B4744), kern: 0, below: 116)

    let arrow = NSBezierPath()
    arrow.move(to: fromTop(296, 215))
    arrow.line(to: fromTop(384, 215))
    arrow.move(to: fromTop(368, 199))
    arrow.line(to: fromTop(384, 215))
    arrow.line(to: fromTop(368, 231))
    arrow.lineWidth = 5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    artworkColor(0x09846A).setStroke()
    arrow.stroke()
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    bitmap.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    paintBackground()
    let name = scale == 1 ? "background.png" : "background@\(scale)x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("Support/DMG/\(name)"))
}
print("Wrote Support/DMG")
