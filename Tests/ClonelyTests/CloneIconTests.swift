import AppKit
import XCTest
@testable import ClonelyKit

final class CloneIconTests: BundleTestCase {
    private let ls = URL(fileURLWithPath: "/bin/ls")

    private func image(_ color: NSColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 256, height: 256))
        image.lockFocus()
        color.setFill()
        NSRect(x: 0, y: 0, width: 256, height: 256).fill()
        image.unlockFocus()
        return image
    }

    private func corner(of wrapper: URL) throws -> NSColor {
        let icon = try ProfileArtwork.readArtwork(at: CloneIcon.file(in: wrapper))
        let bitmap = try XCTUnwrap(ProfileArtwork.scaledArtwork(icon, side: 64).tiffRepresentation.flatMap(NSBitmapImageRep.init))
        return try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 4, y: bitmap.pixelsHigh / 4)?.usingColorSpace(.sRGB))
    }

    private func spec(artwork: Bool = false) throws -> CloneSpec {
        let original = try TestBundles.createSampleBundle(named: "Fake", applicationID: "com.x.fake", electron: true,
                                                      extras: artwork ? [.icon] : [], in: tmp)
        let target = try SourceInspection.readSource(original)
        return .init(name: "Fake Work", profileKey: "fake-work", originalApp: target)
    }

    private func generator(drawing color: NSColor?) -> CloneBuilder {
        CloneBuilder(launcherTool: ls, bootstrapRevision: "1", drawIcon: { _ in color.map(self.image) })
    }

    private func scanned(_ out: URL) throws -> Clone {
        try XCTUnwrap(CloneStore.discoverProfiles(installFolder: out, userHome: tmp.path).first)
    }

    private func forgetRecipe(_ wrapper: URL) throws {
        let file = wrapper.appendingPathComponent("Contents/Info.plist")
        var plist = try XCTUnwrap(ClonePlist.bundleMetadata(of: wrapper))
        plist[ClonelyPlistKey.icon] = nil
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: file)
    }

    func testRecipesSurviveBeingWrittenDown() {
        for icon in [CloneIcon.sourceArtwork, .importedImage, .marked(.systemRed, letter: ""), .marked(.systemBlue, letter: "W"), .marked(.systemPink, letter: "\u{1F3E0}")] {
            XCTAssertEqual(CloneIcon(recipeString: icon.recipeString), icon)
        }
        for text in ["", "badge", "badge:brown:W", "original:x"] { XCTAssertNil(CloneIcon(recipeString: text), text) }
    }

    func testABadgeFollowsTheOriginalIconOnEveryRebuild() throws {
        let out = tmp.appendingPathComponent("out"), spec = try spec()
        let first = try generator(drawing: .red).installCopy(spec, artwork: .marked(.systemBlue, letter: "W"), in: out)
        XCTAssertGreaterThan(try corner(of: first).redComponent, 0.8)
        XCTAssertEqual(try scanned(out).icon, .marked(.systemBlue, letter: "W"))
        let second = try generator(drawing: .green).installCopy(spec, artwork: .reuseArtwork, in: out)
        XCTAssertGreaterThan(try corner(of: second).greenComponent, 0.8)
        XCTAssertGreaterThan(try corner(of: second).greenComponent, try corner(of: second).redComponent + 0.3)
        XCTAssertEqual(try scanned(out).icon, .marked(.systemBlue, letter: "W"))
        XCTAssertEqual(try scanned(out).iconStyle, IconStyle.current)
    }

    func testARebuildKeepsTheOldPictureWhenDrawingFails() throws {
        let out = tmp.appendingPathComponent("out"), spec = try spec()
        _ = try generator(drawing: .red).installCopy(spec, artwork: .marked(.systemBlue), in: out)
        let second = try generator(drawing: nil).installCopy(spec, artwork: .reuseArtwork, in: out)
        XCTAssertGreaterThan(try corner(of: second).redComponent, 0.8)
    }

    func testAnOwnImageIsKept() throws {
        let out = tmp.appendingPathComponent("out"), spec = try spec()
        let picture = tmp.appendingPathComponent("own.icns")
        try ProfileArtwork.exportIcon(image(.purple), to: picture)
        let first = try generator(drawing: .red).installCopy(spec, artwork: .importedImage(picture), in: out)
        let before = try Data(contentsOf: CloneIcon.file(in: first))
        try FileManager.default.removeItem(at: picture)
        let second = try generator(drawing: .green).installCopy(spec, artwork: .reuseArtwork, in: out)
        XCTAssertEqual(try Data(contentsOf: CloneIcon.file(in: second)), before)
        XCTAssertEqual(try scanned(out).icon, .importedImage)
    }

    func testCopiesWithoutARecipeAreRecognized() throws {
        let out = tmp.appendingPathComponent("out"), spec = try spec()
        for color in BadgeTint.allCases {
            let wrapper = try generator(drawing: .black).installCopy(spec, artwork: .marked(color), in: out)
            try forgetRecipe(wrapper)
            XCTAssertEqual(try scanned(out).icon, .marked(color, letter: ""), color.rawValue)
        }
        let picture = tmp.appendingPathComponent("own.icns")
        try ProfileArtwork.exportIcon(image(.systemRed), to: picture)
        let wrapper = try generator(drawing: .black).installCopy(spec, artwork: .importedImage(picture), in: out)
        try forgetRecipe(wrapper)
        XCTAssertEqual(try scanned(out).icon, .importedImage, "a plain red picture is not a badge")
    }

    func testACopyWithTheOriginalPictureFollowsTheOriginal() throws {
        let out = tmp.appendingPathComponent("out")
        let spec = try spec(artwork: true)
        let app = spec.originalApp.url
        let first = try generator(drawing: .black).installCopy(spec, artwork: .sourceArtwork, in: out)
        try forgetRecipe(first)
        XCTAssertEqual(try scanned(out).icon, .sourceArtwork)
        let shipped = try XCTUnwrap(CloneIcon.originalFile(of: app))
        try forgetRecipe(first)
        let second = try generator(drawing: .black).installCopy(spec, artwork: .reuseArtwork, in: out)
        try ProfileArtwork.exportIcon(image(.green), to: shipped)
        let third = try generator(drawing: .black).installCopy(spec, artwork: .reuseArtwork, in: out)
        XCTAssertEqual(second, third)
        XCTAssertEqual(try Data(contentsOf: CloneIcon.file(in: third)), try Data(contentsOf: shipped))
    }

    func testTheClosestColorWinsWhenTwoAreAlike() {
        let red: [CGFloat] = [1.00, 0.22, 0.24, 1], pink: [CGFloat] = [1.00, 0.18, 0.31, 1]
        let shades = [(color: BadgeTint.systemRed, shade: red), (color: .systemPink, shade: pink)]
        XCTAssertEqual(ProfileArtwork.closest(to: [pink, pink], among: shades), .systemPink)
        XCTAssertEqual(ProfileArtwork.closest(to: [red, red], among: shades), .systemRed)
        XCTAssertEqual(ProfileArtwork.closest(to: [pink], among: shades.reversed()), .systemPink)
        XCTAssertNil(ProfileArtwork.closest(to: [red, [0, 0, 0, 1]], among: shades))
    }

    func testTheEarlierLargerBadgeIsRecognized() throws {
        let side: CGFloat = 512
        for color in BadgeTint.allCases {
            let icon = NSImage(size: NSSize(width: side, height: side))
            icon.lockFocus()
            NSColor.black.setFill()
            NSRect(x: 50, y: 50, width: 412, height: 412).fill()
            let circle = NSBezierPath(ovalIn: NSRect(x: side * 0.58, y: side * 0.04, width: side * 0.38, height: side * 0.38))
            ProfileArtwork.systemTint(color).setFill()
            circle.fill()
            NSColor.white.setStroke()
            circle.lineWidth = side * 0.02
            circle.stroke()
            icon.unlockFocus()
            XCTAssertEqual(ProfileArtwork.plainBadgeColor(in: icon), color, color.rawValue)
        }
        XCTAssertNil(ProfileArtwork.plainBadgeColor(in: image(.white)))
    }
}
