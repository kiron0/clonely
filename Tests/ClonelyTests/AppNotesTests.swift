import XCTest
@testable import ClonelyKit

final class AppNotesTests: BundleTestCase {
    private func notes(_ id: String, codex: Bool = false) throws -> [String] {
        let app = try TestBundles.createSampleBundle(named: "App " + UUID().uuidString, applicationID: id, electron: true, in: tmp)
        if codex { try TestBundles.directory(app.appending(path: "Contents/Resources/codex-cli")) }
        return AppNotes.lines(for: app, applicationID: id)
    }

    func testAppsThatDifferSayHow() throws {
        let claude = try notes("com.anthropic.claudefordesktop").joined(separator: " ")
        for detail in ["password", "Always Allow", "Claude Code", "Local devices"] { XCTAssertTrue(claude.contains(detail), detail) }
        XCTAssertTrue(try notes("com.microsoft.VSCode").joined().contains("extensions"))
        for codex in [try notes("com.openai.codex"), try notes("com.x.other", codex: true)] { XCTAssertTrue(codex.joined().contains("Codex")) }
        XCTAssertTrue(try notes("com.openai.codex").joined().contains("Skydive only works in the original"))
        XCTAssertFalse(try notes("com.x.other", codex: true).joined().contains("Skydive"))
        let discord = try notes(DiscordLauncher.bundleID).joined(separator: " ")
        XCTAssertTrue(discord.contains("2 GB"))
        XCTAssertTrue(discord.contains("Dock"))
    }

    func testEveryAppMentionsPasskeysOnceAndLast() throws {
        for id in ["com.anthropic.claudefordesktop", "com.microsoft.VSCode", "com.openai.codex", DiscordLauncher.bundleID, "com.x.plain"] {
            let lines = try notes(id)
            XCTAssertEqual(lines.filter { $0.contains("Passkeys") }, [lines.last], id)
            XCTAssertLessThanOrEqual(lines.count, 4, id)
            for line in lines { XCTAssertTrue(line.hasSuffix("."), line) }
        }
        XCTAssertEqual(try notes("com.x.plain").count, 1)
    }

    func testOnlyDiscordNeedsItsOwnDownload() {
        XCTAssertFalse(AppNotes.sharesFiles(applicationID: DiscordLauncher.bundleID))
        XCTAssertTrue(AppNotes.sharesFiles(applicationID: "com.microsoft.VSCode"))
    }

    func testAppsAreFoundByPartOfTheirName() throws {
        let folder = tmp.appending(path: "Apps")
        try TestBundles.directory(folder)
        for name in ["Visual Studio Code", "Émile Desk", "Slack"] {
            try TestBundles.createSampleBundle(named: name, applicationID: "com.x." + UUID().uuidString, electron: true, in: folder)
        }
        let apps = InstalledApps.survey(in: [folder])
        func found(_ query: String) -> [String] { apps.filter { $0.matches(query) }.map(\.name) }
        XCTAssertEqual(found("  ").count, 3)
        XCTAssertEqual(found("studio"), ["Visual Studio Code"])
        XCTAssertEqual(found("emile "), ["Émile Desk"])
        XCTAssertEqual(found("app"), [])
    }
}
