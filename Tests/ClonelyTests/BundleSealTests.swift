import XCTest
@testable import ClonelyKit

final class BundleSealTests: BundleTestCase {
    private let launcher = URL(fileURLWithPath: "/usr/bin/true")

    private func signedApp(_ name: String = "Orchid") throws -> URL {
        let app = try example(name)
        let contents = app.appending(path: "Contents")
        try files.removeItem(at: contents.appending(path: "MacOS/\(name)"))
        try files.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: contents.appending(path: "MacOS/\(name)"))
        for path in ["Resources/en.lproj/a.strings", "Resources/data/b.bin", "Resources/icon.icns", "embedded.provisionprofile"] {
            let file = contents.appending(path: path)
            try TestBundles.directory(file.deletingLastPathComponent())
            try Data(path.utf8).write(to: file)
        }
        let helper = contents.appending(path: "Frameworks/\(name) Helper.app/Contents")
        try TestBundles.directory(helper.appending(path: "MacOS"))
        try TestBundles.save(["CFBundleIdentifier": "test.helper", "CFBundleExecutable": "Helper", "CFBundlePackageType": "APPL"], in: helper)
        try files.copyItem(at: URL(fileURLWithPath: "/bin/cat"), to: helper.appending(path: "MacOS/Helper"))
        for item in [helper.deletingLastPathComponent(), app] { try LocalSignature.signLocally(item) }
        XCTAssertTrue(LocalSignature.isIntact(app, includingNestedCode: true))
        return app
    }

    private func clone(_ source: URL) throws -> URL {
        let request = CloneSpec(name: "Studio", profileKey: "studio", originalApp: try SourceInspection.readSource(source))
        return try CloneBuilder(launcherTool: launcher).installCopy(request, artwork: .marked(.systemPurple, letter: "S"), in: output)
    }

    private func sealed(_ app: URL) throws -> NSDictionary {
        let bytes = try Data(contentsOf: app.appending(path: "Contents/_CodeSignature/CodeResources"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? NSDictionary)
    }

    func testTheReusedSealListsExactlyWhatAppleListsItself() throws {
        let app = try clone(signedApp())
        XCTAssertTrue(LocalSignature.isIntact(app, includingNestedCode: true))
        let reused = try sealed(app)
        try LocalSignature.signLocally(app)
        let apple = try sealed(app)
        for section in ["files", "files2", "rules", "rules2"] {
            XCTAssertEqual(reused[section] as? NSDictionary, apple[section] as? NSDictionary, section)
        }
    }

    func testReuseIsActuallyUsedForSignedApps() throws {
        let source = try signedApp()
        let app = try clone(source)
        XCTAssertTrue(try XCTUnwrap(BundleSeal(original: source)).apply(to: app, launcher: ClonePlist.bootstrapName, signed: [
            "Frameworks/Orchid Helper.app", "MacOS/Orchid",
        ], added: ["Resources/icon.icns"]))
        XCTAssertTrue(LocalSignature.isIntact(app, includingNestedCode: true))
    }

    func testAnyLaterChangeIsStillNoticed() throws {
        let app = try clone(signedApp())
        let file = app.appending(path: "Contents/Resources/data/b.bin")
        try Data("changed".utf8).write(to: file)
        XCTAssertFalse(LocalSignature.isIntact(app))
    }

    func testAnOriginalWithExtraFilesStillGetsAValidClone() throws {
        let source = try signedApp()
        try Data("extra".utf8).write(to: source.appending(path: "Contents/Resources/extra.txt"))
        XCTAssertTrue(LocalSignature.isIntact(try clone(source), includingNestedCode: true))
    }

    private func signedCode(of binary: Data) -> [Range<Int>] {
        func number(_ offset: Int) -> Int { binary[offset..<(offset + 4)].reduce(0) { $0 << 8 | Int($1) } }
        guard number(0) == 0xCAFE_BABE else { return [0..<binary.count] }
        return (0..<number(4)).map { index in
            let start = number(16 + index * 20)
            return start..<(start + number(20 + index * 20))
        }
    }

    func testADamagedFrameworkIsNeverInstalled() throws {
        let source = try signedApp()
        let binary = source.appending(path: "Contents/Frameworks/Electron Framework.framework/Versions/A/Electron Framework")
        let intact = try Data(contentsOf: binary)
        let architectures = signedCode(of: intact)
        XCTAssertGreaterThan(architectures.count, 1)
        for code in architectures {
            var bytes = intact
            bytes[code.lowerBound + code.count / 3] ^= 0xFF
            try bytes.write(to: binary)
            XCTAssertThrowsError(try clone(source), "\(code)")
            XCTAssertEqual(library.count, 0)
            XCTAssertEqual((try? files.contentsOfDirectory(atPath: output.path)) ?? [], [])
        }
        try intact.write(to: binary)
        XCTAssertTrue(LocalSignature.isIntact(try clone(source), includingNestedCode: true))
    }

    func testTheClonedLauncherRuns() throws {
        let process = Process()
        process.executableURL = try clone(signedApp()).appending(path: "Contents/MacOS/\(ClonePlist.bootstrapName)")
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }
}
