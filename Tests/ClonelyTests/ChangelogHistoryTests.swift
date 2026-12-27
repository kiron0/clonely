import XCTest
@testable import ClonelyKit

final class ChangelogHistoryTests: XCTestCase {
    private let tag = "3.5"
    private var prefs: UserDefaults!

    override func setUpWithError() throws { prefs = try TestBundles.temporaryDefaults(for: self) }

    private func visit(_ version: String, returning: Bool = false) -> String? {
        let notes = ChangelogEntry(version: tag, changes: [.init(title: "Profiles", detail: "New")])
        return Changelog.consumeUnreadRelease(current: version, defaults: prefs, hasClones: returning, history: [notes])?.version
    }

    func testFirstInstallAndLegacyUsers() {
        XCTAssertNil(visit(tag))
        XCTAssertNil(visit(tag, returning: true))
        prefs.removeObject(forKey: Changelog.lastReadReleaseKey)
        XCTAssertEqual(visit(tag, returning: true), tag)
        prefs.removeObject(forKey: Changelog.lastReadReleaseKey)
        prefs.set(Date(), forKey: "update.lastChecked")
        XCTAssertEqual(visit(tag), tag)
    }

    func testOnlyForwardProgressCanShowNotes() {
        XCTAssertNil(visit("local", returning: true))
        XCTAssertNil(prefs.string(forKey: Changelog.lastReadReleaseKey))
        XCTAssertNil(visit("2"))
        XCTAssertEqual(visit(tag), tag)
        for version in [tag, "1", tag, "99"] { XCTAssertNil(visit(version, returning: true)) }
        XCTAssertEqual(prefs.string(forKey: Changelog.lastReadReleaseKey), "99")
    }

    private func repositoryFile(_ path: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(path))
    }

    func testPackageBundleAndChangelogAgree() throws {
        let package = try JSONSerialization.jsonObject(with: repositoryFile("package.json")) as? [String: Any]
        let version = try XCTUnwrap(package?["version"] as? String)
        let releases = Changelog.readEntries(String(decoding: try repositoryFile("CHANGELOG.md"), as: UTF8.self))
        XCTAssertNotNil(Changelog.entry(for: version, in: releases), "CHANGELOG.md has no notes for \(version).")
        let info = try PropertyListSerialization.propertyList(
            from: repositoryFile("Support/Info.plist"), format: nil) as? [String: Any]
        XCTAssertEqual(info?["CFBundleShortVersionString"] as? String, version)
    }

    func testNotesNameWhereDiscordDiffers() throws {
        let releases = Changelog.readEntries(String(decoding: try repositoryFile("CHANGELOG.md"), as: UTF8.self))
        let notes = try XCTUnwrap(Changelog.entry(for: "1.0.1", in: releases)).changes
        func detail(_ title: String) -> String { notes.first { $0.title == title }?.detail ?? "" }
        XCTAssertTrue(detail("App updates").contains("new versions come from Discord"))
        XCTAssertTrue(detail("Sign-in links").contains("the copy you used last"))
        XCTAssertTrue(detail("Discord").contains("about 2 GB"))
    }

    func testChangelogParsing() {
        let releases = Changelog.readEntries("""
            # Changelog

            ## 2.0.0

            ### Added

            - **One: Two**: First detail.
            - plain line
            - **Three**: Second detail.

            ## Unreleased

            - **Hidden**: Not a version.

            ## 1.9.0

            """)
        XCTAssertEqual(releases, [ChangelogEntry(version: "2.0.0", changes: [
            .init(title: "One: Two", detail: "First detail."), .init(title: "Three", detail: "Second detail."),
        ])])
    }

    func testHumanReadableLists() {
        let names = ["Studio", "Home", "Private"]
        for (count, expected) in ["", "Studio", "Studio and Home", "Studio, Home and Private"].enumerated() {
            XCTAssertEqual(Changelog.joinedTitles(Array(names.prefix(count))), expected)
        }
    }
}
