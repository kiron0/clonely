import XCTest
import AppKit
@testable import ClonelyKit

final class CloneInstallationTests: BundleTestCase {
    private func request(assets: Bool = false, nested: Bool = false) throws -> CloneSpec {
        var options: Set<TestBundles.Extra> = [.profile, .documents]
        if nested { options.insert(.nestedCode) }
        if assets { options.insert(.icon) }
        let source = try TestBundles.createSampleBundle(named: "Reader", applicationID: "test.reader", electron: true,
                                                    schemes: ["reader"], extras: options, assetName: "Catalog", in: tmp)
        return .init(name: "Notebook", profileKey: "notes", originalApp: try SourceInspection.readSource(source))
    }

    private func installSample(_ job: CloneSpec, _ style: ArtworkChoice = .marked(.systemGreen)) throws -> URL {
        try builder.installCopy(job, artwork: style, in: output)
    }

    func testContentsAndRegistration() throws {
        let bundle = try installSample(request())
        XCTAssertEqual(bundle.lastPathComponent, "Notebook.app")
        let root = bundle.appending(path: "Contents")
        for item in ["PkgInfo", "Resources/icon.icns", "Frameworks/Electron Framework.framework"] {
            XCTAssertTrue(files.fileExists(atPath: root.appending(path: item).path), item)
        }
        for tool in ["clonely-launcher", "Reader"] {
            XCTAssertTrue(files.isExecutableFile(atPath: root.appending(path: "MacOS/" + tool).path), tool)
        }
        let fields = try metadata(bundle)
        let expected = ["CFBundleIdentifier": "io.coreify.clonely.notes", "CFBundleName": "Reader",
                        "CFBundleDisplayName": "Notebook", "CFBundleExecutable": "clonely-launcher",
                        ClonelyPlistKey.cloneSlug: "notes", ClonelyPlistKey.sourceBinary: "Reader",
                        ClonelyPlistKey.copiedRelease: "1.0 (100)", "CFBundleIconFile": "icon.icns"]
        for (field, value) in expected { XCTAssertEqual(fields[field] as? String, value, field) }
        for key in ["CFBundleIconName", "CFBundleDocumentTypes"] { XCTAssertNil(fields[key]) }
        XCTAssertEqual(SchemeRegistry.schemes(in: fields), ["reader"])
    }

    func testProfileAndQuarantineAreRemovedOnlyOnTheCopy() throws {
        let job = try request()
        let app = job.originalApp.url
        let attribute = "com.apple.quarantine", mark = "0083;00000000;Safari;"
        let executable = "Contents/MacOS/Reader"
        for item in [app, app.appending(path: executable)] {
            XCTAssertEqual(setxattr(item.path, attribute, mark, mark.utf8.count, 0, 0), 0)
        }
        let clone = try installSample(job)
        for item in [clone, clone.appending(path: executable)] {
            XCTAssertEqual(getxattr(item.path, attribute, nil, 0, 0, 0), -1)
        }
        let profile = "Contents/embedded.provisionprofile"
        XCTAssertTrue(files.fileExists(atPath: app.appending(path: profile).path))
        XCTAssertFalse(files.fileExists(atPath: clone.appending(path: profile).path))
        XCTAssertNil(try metadata(app)[ClonelyPlistKey.cloneSlug])
        XCTAssertEqual(try metadata(app)["CFBundleIdentifier"] as? String, "test.reader")
    }

    func testAllNestedExecutablesPassSignatureChecks() throws {
        let result = try installSample(request(nested: true))
        let loose = ["MacOS/Reader", "MacOS/Reader-native", "MacOS/clonely-launcher", "Frameworks/Reader Helper.app"]
        for file in [result] + loose.map({ result.appending(path: "Contents/" + $0) }) {
            XCTAssertEqual(LocalSignature.signingStyle(file), "adhoc", file.path)
        }
        let report = try SystemTool("/usr/bin/codesign", arguments: ["--strict", "--verify", result.path])
        XCTAssertEqual(report.status, 0, report.diagnostic)
    }

    func testRenameRetainsOneInstallation() throws {
        let job = try request()
        _ = try installSample(job)
        let renamed = try installSample(.init(name: "Archive", profileKey: job.profileKey, originalApp: job.originalApp), .marked(.systemPurple))
        XCTAssertEqual(renamed.lastPathComponent, "Archive.app")
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path), ["Archive.app"])
    }

    func testOccupiedNamesAreProtected() throws {
        let job = try request()
        let installed = try installSample(job)
        let other = try TestBundles.createSampleBundle(named: "Other", applicationID: "test.external", electron: false, in: output)
        for taken in [installed, other] {
            let before = try metadata(taken)
            let title = taken.deletingPathExtension().lastPathComponent
            let collision = CloneSpec(name: title, profileKey: "separate", originalApp: job.originalApp)
            XCTAssertThrowsError(try installSample(collision)) { failure in
                guard case CloneBuildError.nameInUse = failure else { return XCTFail(String(describing: failure)) }
            }
            XCTAssertEqual(try metadata(taken) as NSDictionary, before as NSDictionary)
        }
    }

    func testMissingLauncherLeavesWorkingCopyAndNoDraft() throws {
        let job = try request()
        let installed = try installSample(job)
        let broken = CloneBuilder(launcherTool: tmp.appending(path: "missing"))
        XCTAssertThrowsError(try broken.installCopy(job, artwork: .sourceArtwork, in: output))
        XCTAssertTrue(files.isExecutableFile(atPath: installed.appending(path: "Contents/MacOS/clonely-launcher").path))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path), [installed.lastPathComponent])
    }

    func testAnUnreadableOriginalLeavesNoPartialCopy() throws {
        let job = try request()
        let locked = job.originalApp.url.appending(path: "Contents/Resources/locked")
        try TestBundles.directory(locked.deletingLastPathComponent())
        try Data("x".utf8).write(to: locked)
        try files.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        defer { try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path) }
        XCTAssertThrowsError(try installSample(job))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path), [])
    }

    func testPNGConversionIncludesRetinaRepresentation() throws {
        let picture = tmp.appending(path: "art.png")
        let image = TestBundles.solid(128, .purple)
        let raster = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init))
        try XCTUnwrap(raster.representation(using: .png, properties: [:])).write(to: picture)
        let bundle = try installSample(request(), .importedImage(picture))
        let converted = try XCTUnwrap(NSImage(contentsOf: CloneIcon.file(in: bundle)))
        XCTAssertTrue(converted.representations.contains { $0.pixelsWide >= 1024 })
    }

    func testKeepBadgeAndSourceIconWithOrWithoutBundledArtwork() throws {
        let job = try request(assets: true)
        let original = CloneIcon.file(in: job.originalApp.url)
        let sourceBytes = try Data(contentsOf: original)
        let initial = try installSample(job, .sourceArtwork)
        XCTAssertEqual(try Data(contentsOf: CloneIcon.file(in: initial)), sourceBytes)
        for hasArtwork in [true, false] {
            if !hasArtwork { try files.removeItem(at: original) }
            let badge = try installSample(job, .marked(.systemPink))
            let bytes = try Data(contentsOf: CloneIcon.file(in: badge))
            XCTAssertNotEqual(bytes, sourceBytes)
            let rebuilt = try installSample(job, .reuseArtwork)
            XCTAssertEqual(try Data(contentsOf: CloneIcon.file(in: rebuilt)), bytes)
        }
    }

    func testIconLookupAcceptsStemWithoutExtension() throws {
        let job = try request()
        let root = job.originalApp.url.appending(path: "Contents")
        try TestBundles.directory(root.appending(path: "Resources"))
        let picture = root.appending(path: "Resources/Branded.icns")
        try ProfileArtwork.exportIcon(TestBundles.solid(64, .orange), to: picture)
        var fields = try metadata(job.originalApp.url)
        fields["CFBundleIconFile"] = "Branded"
        try TestBundles.save(fields, in: root)
        let result = try installSample(job, .sourceArtwork)
        XCTAssertEqual(try Data(contentsOf: CloneIcon.file(in: result)), try Data(contentsOf: picture))
    }

    func testFallbackIconsAndCatalogPrecedenceAcrossRebuilds() throws {
        let job = try request()
        let cases: [(ArtworkChoice, String?)] = [(.reuseArtwork, nil), (.sourceArtwork, "Catalog"), (.reuseArtwork, "Catalog"),
                                             (.marked(.systemYellow), nil), (.reuseArtwork, nil)]
        for (selection, catalog) in cases {
            let bundle = try installSample(job, selection)
            XCTAssertEqual(try metadata(bundle)["CFBundleIconName"] as? String, catalog)
            XCTAssertNotNil(NSImage(contentsOf: CloneIcon.file(in: bundle)))
        }
    }

    func testBuildLeavesAnotherDraftInPlace() throws {
        let job = try request()
        let draft = output.appending(path: ".clonely-staging-notes.app/Contents")
        try TestBundles.directory(draft)
        try TestBundles.save(TestBundles.minimalPlist(spec: job), in: draft)
        let finished = try installSample(job)
        XCTAssertTrue(files.isExecutableFile(atPath: finished.appending(path: "Contents/MacOS/clonely-launcher").path))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path).sorted(), [".clonely-staging-notes.app", "Notebook.app"])
    }

    func testRefusesANameThatEscapesTheOutputFolder() throws {
        let source = try request().originalApp
        let escape = CloneSpec(name: "../outside", profileKey: "notes", originalApp: source)
        XCTAssertThrowsError(try installSample(escape))
        XCTAssertFalse(files.fileExists(atPath: tmp.appending(path: "outside.app").path))
    }

    func testACloneOpenedDuringTheRebuildIsLeftAlone() throws {
        let job = try request()
        let installed = try installSample(job)
        let marker = installed.appending(path: "marker")
        try Data().write(to: marker)
        XCTAssertThrowsError(try builder.installCopy(job, artwork: .reuseArtwork, in: output, canReplace: { false })) {
            guard case CloneBuildError.startedMeanwhile = $0 else { return XCTFail(String(describing: $0)) }
        }
        XCTAssertTrue(files.fileExists(atPath: marker.path))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path), [installed.lastPathComponent])
    }

    func testARebuildLeavesNoHiddenCopies() throws {
        let job = try request()
        _ = try installSample(job)
        let renamed = CloneSpec(name: "Second Edition", profileKey: job.profileKey, originalApp: job.originalApp)
        _ = try installSample(renamed, .reuseArtwork)
        XCTAssertEqual(try files.contentsOfDirectory(atPath: output.path), ["Second Edition.app"])
    }

    func testFontsTravelWithTheCloneThroughItsOwnRebuild() throws {
        let assets = tmp.appending(path: "Fonts")
        try TestBundles.directory(assets)
        let contents = Data("sample font".utf8)
        try contents.write(to: assets.appending(path: "body.woff2"))
        let job = try request()
        let initial = CloneBuilder(launcherTool: URL(fileURLWithPath: "/bin/ls"), fonts: assets)
        let first = try initial.installCopy(job, artwork: .sourceArtwork, in: output)
        let update = CloneBuilder(launcherTool: first.appending(path: "Contents/MacOS/clonely-launcher"),
                                  bootstrapRevision: nil, fonts: CloneBuilder.fontsFolder(in: first))
        let result = try update.installCopy(job, artwork: .reuseArtwork, in: output)
        let font = CloneBuilder.fontsFolder(in: result).appending(path: "body.woff2")
        XCTAssertEqual(try Data(contentsOf: font), contents)
    }
}
