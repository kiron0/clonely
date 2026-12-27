import XCTest
@testable import ClonelyKit

final class SettingsSupportTests: BundleTestCase {
    private func makeClone(named name: String, profileKey: String) throws -> Clone {
        _ = try install(example(links: ["orchid"]), label: name, key: profileKey)
        return try XCTUnwrap(library.first { $0.profileKey == profileKey })
    }

    func testSharedPreferencesAreOnUntilTurnedOff() throws {
        let defaults = try TestBundles.temporaryDefaults(for: self)
        XCTAssertTrue(SharedPreferences.isOn(SharedPreferences.routesLinks, in: defaults))
        XCTAssertTrue(SharedPreferences.isOn(SharedPreferences.routesLinks, in: nil))
        defaults.set(false, forKey: SharedPreferences.routesLinks)
        XCTAssertFalse(SharedPreferences.isOn(SharedPreferences.routesLinks, in: defaults))
        XCTAssertTrue(SharedPreferences.isOn(SharedPreferences.suggestsRelaunch, in: defaults))
    }

    func testReportLeavesOutCloneNamesAndPaths() throws {
        let clone = try makeClone(named: "Private Client Name", profileKey: "private-client-name")
        let report = Diagnostics.report(releaseNumber: "1.0.0", system: "macOS 15", clones: [clone],
                                        running: [clone.profileKey], damaged: [clone.profileKey])
        XCTAssertTrue(report.contains(clone.sourceTitle))
        XCTAssertTrue(report.contains("running"))
        XCTAssertTrue(report.contains("needs repair"))
        XCTAssertFalse(report.localizedCaseInsensitiveContains("private"))
        XCTAssertFalse(report.contains(tmp.path))
        XCTAssertFalse(report.contains("Recent problems"))
        let failed = Diagnostics.report(releaseNumber: "1.0.0", system: "macOS 15", clones: [], running: [], damaged: [],
                                        problems: ["CloneBuildError.failedCheck", "NSPOSIXErrorDomain 28"])
        XCTAssertTrue(failed.hasSuffix("Recent problems: CloneBuildError.failedCheck, NSPOSIXErrorDomain 28"))
    }

    func testLeftoverDataSkipsClonesLinksAndOddNames() throws {
        let clone = try makeClone(named: "Kept", profileKey: "kept")
        let fm = FileManager.default
        let root = CloneData.browserFolder(profileKey: "kept", userHome: tmp.path).deletingLastPathComponent().deletingLastPathComponent()
        for name in ["kept/data", "old-one/data", "Not A Slug"] {
            try fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        try Data("x".utf8).write(to: root.appendingPathComponent("file"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("linked"), withDestinationURL: tmp)
        let found = CloneStore.leftoverData(userHome: tmp.path, clones: [clone])
        XCTAssertEqual(found.map(\.lastPathComponent), ["old-one"])
    }

    func testLeftoverDataIsEmptyWithoutADataFolder() {
        XCTAssertEqual(CloneStore.leftoverData(userHome: tmp.appendingPathComponent("none").path, clones: []), [])
    }
}
