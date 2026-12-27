import XCTest
@testable import ClonelyKit

final class BundleMetadataTests: BundleTestCase {
    private var request: CloneSpec {
        let source = SourceBundle(url: URL(fileURLWithPath: "/Applications/Ink.app"), applicationID: "test.ink",
                               name: "Ink", executable: "Writer", linkSchemes: ["ink"])
        return .init(name: "Notebook", profileKey: "notes", originalApp: source)
    }

    func testBundleAndLaunchIdentityRoundTrip() throws {
        let inherited: [String: Any] = ["CFBundleName": "Ink", "LSMinimumSystemVersion": "13.0",
                                        "CFBundleShortVersionString": "4.2", "CFBundleVersion": "17",
                                        "ElectronAsarIntegrity": ["Resources/app.asar": ["hash": "test"]]]
        let removed = ["CFBundleIconName", "CFBundleDocumentTypes", "UTExportedTypeDeclarations", "UTImportedTypeDeclarations"]
        var source = inherited
        for field in removed { source[field] = "old" }
        let info = ClonePlist.metadataForCopy(source, spec: request)
        let expected = ["CFBundleIdentifier": "io.coreify.clonely.notes", "CFBundleExecutable": "clonely-launcher",
                        "CFBundleDisplayName": "Notebook", "CFBundleIconFile": "icon.icns"]
        for (field, value) in expected { XCTAssertEqual(info[field] as? String, value, field) }
        for field in removed { XCTAssertNil(info[field], field) }
        XCTAssertEqual(info.filter { inherited.keys.contains($0.key) } as NSDictionary, inherited as NSDictionary)
        let expectedConfig = LaunchManifest(sourceID: "test.ink", sourcePath: "/Applications/Ink.app",
                                            sourceBinary: "Writer", profileKey: "notes", name: "Notebook", copiedRelease: "4.2 (17)")
        XCTAssertEqual(LaunchManifest(metadata: info), expectedConfig)
        XCTAssertTrue(PropertyListSerialization.propertyList(info, isValidFor: .xml))
    }

    func testURLDeclarationsKeepOnlyNonemptyCustomGroups() throws {
        let web = ["CFBundleURLSchemes": ["http", "HTTPS", "file", "mailto"]]
        let own: [String: Any] = ["CFBundleURLName": "Ink", "CFBundleURLSchemes": ["http", "ink"]]
        let key = "CFBundleURLTypes"
        let patched = ClonePlist.metadataForCopy([key: [own, web]], spec: request)
        let groups = try XCTUnwrap(patched[key] as? [[String: Any]])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?["CFBundleURLName"] as? String, "Ink")
        XCTAssertEqual(groups.first?["CFBundleURLSchemes"] as? [String], ["ink"])
        XCTAssertNil(ClonePlist.metadataForCopy([key: [web]], spec: request)[key])
    }

    func testPartialVersionInformationAndOnDiskLookup() throws {
        let short = "CFBundleShortVersionString", number = "CFBundleVersion"
        let examples: [([String: String], String?)] = [([short: "4", number: "16"], "4 (16)"), ([short: "4"], "4"), ([number: "16"], "(16)"), ([:], nil)]
        for (fields, result) in examples { XCTAssertEqual(ClonePlist.releaseLabel(of: fields), result) }
        XCTAssertNil(ClonePlist.releaseLabel(ofBundleAt: output))
        XCTAssertEqual(ClonePlist.releaseLabel(ofBundleAt: try example()), "1.0 (100)")
    }
}
