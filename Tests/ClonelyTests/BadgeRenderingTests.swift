import AppKit
import XCTest
@testable import ClonelyKit

final class BadgeRenderingTests: BundleTestCase {
    private func whiteCanvas(size: CGFloat) -> NSImage { TestBundles.solid(size) }

    func testLetterComesFromTheWordThatTellsCopiesApart() {
        let cases = [("Claude Work", "Claude", "W"), ("Claude Personal", "Claude", "P"), ("Claude 2", "Claude", "2"),
                     ("Compass Staging", "MongoDB Compass", "S"), ("Claude", "Claude", "C"), ("\u{E9}cole", "Claude", "\u{C9}"), ("", "Claude", "")]
        for (name, app, letter) in cases { XCTAssertEqual(CloneNaming.badgeLetter(name: name, sourceTitle: app), letter, name) }
    }

    func testTypedLetterIsOneCharacter() {
        let cases = [("w", "W"), ("Work", "W"), (" ", ""), ("", ""), ("\u{DF}", "\u{DF}"), ("\u{1F3E0}", "\u{1F3E0}"), ("7", "7"),
                     (".", ""), ("#", ""), ("\u{995}\u{9BF}", "\u{995}\u{9BF}"), ("\u{1F468}\u{200D}\u{1F4BB}x", "\u{1F468}\u{200D}\u{1F4BB}")]
        for (typed, letter) in cases { XCTAssertEqual(CloneNaming.badgeLetter(from: typed), letter, typed) }
    }

    func testTypingOverALetterReplacesIt() {
        let cases: [(proposed: String, original: String, selection: NSRange, result: String)] = [
            ("w", "", NSRange(location: 0, length: 0), "W"),
            ("WP", "W", NSRange(location: 1, length: 0), "P"),
            ("pW", "W", NSRange(location: 0, length: 0), "P"),
            ("p", "W", NSRange(location: 0, length: 1), "P"),
            ("W ", "W", NSRange(location: 1, length: 0), "W"),
            ("W.", "W", NSRange(location: 1, length: 0), "W"),
            (".", "", NSRange(location: 0, length: 0), ""),
            ("", "W", NSRange(location: 0, length: 1), ""),
            ("Home", "", NSRange(location: 0, length: 0), "H"),
            ("W\u{1F3E0}", "W", NSRange(location: 1, length: 0), "\u{1F3E0}"),
            ("\u{1F3E0}7", "\u{1F3E0}", NSRange(location: 2, length: 0), "7"),
            ("\u{995}\u{9BF}", "\u{995}", NSRange(location: 1, length: 0), "\u{995}\u{9BF}"),
        ]
        for item in cases {
            XCTAssertEqual(CloneNaming.badgeLetter(typing: item.proposed, over: item.original, at: item.selection), item.result,
                           "\(item.original) then \(item.proposed)")
        }
    }

    func testLetterIsDrawnInsideTheBadge() throws {
        func pixels(_ letter: String, _ color: BadgeTint) throws -> [NSColor] {
            let image = ProfileArtwork.applyingBadge(whiteCanvas(size: 256), color: color, letter: letter)
            let rep = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init))
            let frame = ProfileArtwork.badgeFrame(in: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh), hasLetter: !letter.isEmpty)
            let center = Int(frame.midX)
            let reach = Int(frame.width * 0.3)
            return stride(from: -reach, through: reach, by: 2).flatMap { y in
                stride(from: -reach, through: reach, by: 2).compactMap { rep.colorAt(x: center + $0, y: center + y)?.usingColorSpace(.sRGB) }
            }
        }
        for color in BadgeTint.allCases {
            let isInk = { (pixel: NSColor) in
                let level = (pixel.redComponent + pixel.greenComponent + pixel.blueComponent) / 3
                return ProfileArtwork.needsDarkLetter(on: color) ? level < 0.15 : level > 0.95
            }
            XCTAssertGreaterThan(try pixels("W", color).filter(isInk).count, 40, color.rawValue)
            XCTAssertEqual(try pixels("", color).filter(isInk).count, 0, color.rawValue)
        }
    }

    func testBadgeStaysInsideTheIconShapeSoMacOSKeepsItsSize() {
        let side: CGFloat = 1024
        let shape = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
        for hasLetter in [true, false] {
            let frame = ProfileArtwork.badgeFrame(in: NSSize(width: side, height: side), hasLetter: hasLetter)
            let radius = frame.width / 2 + side * 0.01
            for degree in stride(from: 0.0, to: 360, by: 5) {
                let point = CGPoint(x: frame.midX + radius * cos(degree * .pi / 180), y: frame.midY + radius * sin(degree * .pi / 180))
                XCTAssertTrue(shape.contains(point), "\(hasLetter) \(degree)")
            }
        }
    }

    func testRedDotPaintsTheExpectedCenter() throws {
        let input = whiteCanvas(size: 512)
        let result = ProfileArtwork.applyingBadge(input, color: .systemRed)
        XCTAssertEqual(result.size, input.size)
        let bitmap = try XCTUnwrap(result.tiffRepresentation.flatMap(NSBitmapImageRep.init))
        let size = NSSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
        let area = ProfileArtwork.badgeFrame(in: size, hasLetter: false)
        let pixel = try XCTUnwrap(bitmap.colorAt(x: Int(area.midX), y: bitmap.pixelsHigh - Int(area.midY)))
        XCTAssertLessThan(pixel.greenComponent, 0.9)
    }

    func testNormalizationUsesTheLargestRepresentation() throws {
        let source = NSImage(size: .init(width: 32, height: 32))
        for (edge, tint) in [(32, NSColor.red), (1024, NSColor.blue)] {
            let solid = TestBundles.solid(CGFloat(edge), tint)
            let rep = try XCTUnwrap(solid.tiffRepresentation.flatMap(NSBitmapImageRep.init))
            rep.size = source.size
            source.addRepresentation(rep)
        }
        let artwork = ProfileArtwork.applyingBadge(ProfileArtwork.scaledArtwork(source), color: .systemRed)
        let pixels = try XCTUnwrap(artwork.tiffRepresentation.flatMap(NSBitmapImageRep.init))
        let corner = try XCTUnwrap(pixels.colorAt(x: 8, y: 8))
        XCTAssertGreaterThan(corner.blueComponent, 0.5)
        XCTAssertLessThan(corner.redComponent, 0.5)
    }

    func testValidAndInvalidImages() throws {
        let destination = tmp.appending(path: "profile.icns")
        try ProfileArtwork.exportIcon(whiteCanvas(size: 256), to: destination)
        XCTAssertTrue(try ProfileArtwork.readArtwork(at: destination).isValid)
        let invalid = tmp.appending(path: "invalid.png")
        try Data([0, 1, 2, 3]).write(to: invalid)
        XCTAssertThrowsError(try ProfileArtwork.readArtwork(at: invalid))
    }
}
