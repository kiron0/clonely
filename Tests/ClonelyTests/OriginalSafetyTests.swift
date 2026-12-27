import CryptoKit
import XCTest
@testable import ClonelyKit

final class OriginalSafetyTests: BundleTestCase {
    private let fm = FileManager.default

    private var out: URL { tmp.appendingPathComponent("wrappers") }
    private var generator: CloneBuilder { CloneBuilder(launcherTool: URL(fileURLWithPath: "/bin/ls")) }

    private func makeOriginal() throws -> URL {
        try TestBundles.createSampleBundle(named: "Fake", applicationID: "test.safety.original", electron: true, schemes: ["test-safety"],
                                       extras: [.nestedCode, .profile], in: tmp)
    }

    private func spec(_ app: URL, name: String = "Fake Work") throws -> CloneSpec {
        CloneSpec(name: name, profileKey: "fake-work", originalApp: try SourceInspection.readSource(app))
    }

    private func fingerprint(_ root: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        let paths = try XCTUnwrap(fm.enumerator(atPath: root.path)).compactMap { $0 as? String }
        for path in paths {
            let url = root.appendingPathComponent(path)
            let attributes = try fm.attributesOfItem(atPath: url.path)
            let isFile = attributes[.type] as? FileAttributeType == .typeRegular
            let digest = isFile ? SHA256.hash(data: try Data(contentsOf: url)).description : ""
            result[path] = "\(attributes[.modificationDate]!) \(attributes[.posixPermissions]!) \(digest)"
        }
        return result
    }

    func testMakingAndRebuildingACopyNeverChangesTheOriginal() throws {
        let app = try makeOriginal()
        let before = try fingerprint(app)
        try generator.installCopy(try spec(app), artwork: .marked(.systemRed), in: out)
        try generator.installCopy(try spec(app, name: "Renamed"), artwork: .reuseArtwork, in: out)
        XCTAssertEqual(try fingerprint(app), before)
    }

    func testAnOriginalReachedThroughALinkIsCopiedNotEdited() throws {
        let app = try makeOriginal()
        let before = try fingerprint(app)
        let link = tmp.appendingPathComponent("Link.app")
        try fm.createSymbolicLink(at: link, withDestinationURL: app)
        for sharing in [true, false] {
            let copy = tmp.appendingPathComponent("Copy \(sharing).app")
            try BundleCopy.replicate(link, to: copy, sharingBlocks: sharing)
            XCTAssertEqual(try fm.attributesOfItem(atPath: copy.path)[.type] as? FileAttributeType, .typeDirectory)
            try Data("changed".utf8).write(to: copy.appendingPathComponent("Contents/Info.plist"))
        }
        try generator.installCopy(try spec(link), artwork: .marked(.systemRed), in: out)
        XCTAssertEqual(try fingerprint(app), before)
    }

    func testAnAppWhosePartsAreLinksIsRefused() throws {
        let app = try makeOriginal()
        let plist = app.appendingPathComponent("Contents/Info.plist")
        let elsewhere = tmp.appendingPathComponent("elsewhere.plist")
        try fm.moveItem(at: plist, to: elsewhere)
        try fm.createSymbolicLink(at: plist, withDestinationURL: elsewhere)
        let before = try Data(contentsOf: elsewhere)
        XCTAssertThrowsError(try generator.installCopy(try spec(app), artwork: .marked(.systemRed), in: out)) { error in
            guard case BundleCopyError.unusualLayout("Fake") = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try Data(contentsOf: elsewhere), before)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: out.path), [])
    }

    func testACopyThatFailsTheSafetyCheckIsNeverInstalled() throws {
        let app = try makeOriginal()
        let first = try generator.installCopy(try spec(app), artwork: .marked(.systemRed), in: out)
        let marker = try fingerprint(first)
        let framework = app.appendingPathComponent("Contents/Frameworks/Electron Framework.framework")
        let binary = try XCTUnwrap(fm.enumerator(atPath: framework.path)?.compactMap { $0 as? String }
            .map(framework.appendingPathComponent).first { $0.lastPathComponent == "Electron Framework"
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true })
        var bytes = try Data(contentsOf: binary)
        for offset in stride(from: 512, to: bytes.count, by: 1024) { bytes[offset] ^= 0xFF }
        try bytes.write(to: binary)
        XCTAssertThrowsError(try generator.installCopy(try spec(app), artwork: .reuseArtwork, in: out)) { error in
            switch error {
            case CloneBuildError.failedCheck, CloneBuildError.signingToolError: break
            default: XCTFail("\(error)")
            }
        }
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: out.path), ["Fake Work.app"])
        XCTAssertEqual(try fingerprint(first), marker, "the working clone stays")
    }

    func testAnotherAppThatAppearsDuringTheBuildIsLeftAlone() throws {
        let app = try makeOriginal()
        let bystander = out.appendingPathComponent("Fake Work.app/Contents")
        XCTAssertThrowsError(try generator.installCopy(try spec(app), artwork: .marked(.systemRed), in: out, canReplace: {
            try? self.fm.createDirectory(at: bystander, withIntermediateDirectories: true)
            try? Data("mine".utf8).write(to: bystander.appendingPathComponent("file"))
            return true
        })) { error in
            guard case CloneBuildError.nameInUse = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try String(contentsOf: bystander.appendingPathComponent("file"), encoding: .utf8), "mine")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: out.path), ["Fake Work.app"])
    }

    func testAChangedCopyIsNoticed() throws {
        let copy = try generator.installCopy(try spec(try makeOriginal()), artwork: .marked(.systemRed), in: out)
        XCTAssertTrue(LocalSignature.isIntact(copy, includingNestedCode: true))
        XCTAssertTrue(LocalSignature.isIntact(copy))
        let launcher = copy.appendingPathComponent("Contents/MacOS/clonely-launcher")
        try fm.removeItem(at: launcher)
        try fm.copyItem(at: URL(fileURLWithPath: "/bin/cat"), to: launcher)
        XCTAssertFalse(LocalSignature.isIntact(copy))
        XCTAssertFalse(LocalSignature.isIntact(tmp.appendingPathComponent("missing.app")))
    }
}
