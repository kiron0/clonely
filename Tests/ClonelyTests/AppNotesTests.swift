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
        XCTAssertTrue(try notes("com.openai.codex").joined().contains("Skydive, Computer Use, ChatGPT Dot"))
        XCTAssertFalse(try notes("com.x.other", codex: true).joined().contains("Skydive"))
        XCTAssertTrue(try notes("com.openai.codex").joined().contains("push notifications"))
        let discord = try notes(DiscordLauncher.bundleID).joined(separator: " ")
        XCTAssertTrue(discord.contains("2 GB"))
        XCTAssertTrue(discord.contains("Dock"))
    }

    func testLimitsLeaveOutWhatOnlyMattersAtTheStart() throws {
        func limits(_ id: String) throws -> String {
            let app = try TestBundles.createSampleBundle(named: "App " + UUID().uuidString, applicationID: id, electron: true, in: tmp)
            return AppNotes.limits(for: app, applicationID: id).joined(separator: " ")
        }
        XCTAssertTrue(try limits("com.openai.codex").contains("Skydive, Computer Use, ChatGPT Dot and tasks on this Mac"))
        XCTAssertFalse(try limits("com.openai.codex").contains("Codex starts"))
        XCTAssertEqual(try limits("com.anthropic.claudefordesktop"), "Local devices only works in the original.")
        for id in ["com.microsoft.VSCode", DiscordLauncher.bundleID, "com.x.other"] { XCTAssertEqual(try limits(id), "", id) }
    }

    private func sign(_ app: URL, _ rights: [String: Any]) throws {
        let program = app.appending(path: "Contents/MacOS/" + app.deletingPathExtension().lastPathComponent)
        try files.removeItem(at: program)
        try files.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: program)
        let file = tmp.appending(path: UUID().uuidString + ".plist")
        try PropertyListSerialization.data(fromPropertyList: rights, format: .xml, options: 0).write(to: file)
        XCTAssertEqual(try SystemTool("/usr/bin/codesign", arguments: ["--sign", "-", "--force", "--entitlements", file.path, app.path]).status, 0)
    }

    func testSignInLimitsComeFromWhatTheAppItselfUses() throws {
        let app = try example("Orchid")
        func lines(_ id: String = "test.clonely.orchid") -> [String] { AppNotes.lines(for: app, applicationID: id) }
        XCTAssertEqual(lines(), [])
        let passkeys = ["com.apple.developer.associated-domains": ["applinks:x.com", "webcredentials:x.com"]]
        try sign(app, passkeys)
        XCTAssertEqual(lines(), ["Passkeys don\u{2019}t work in a clone. Sign in another way."])
        try sign(app, ["keychain-access-groups": ["T.com.x.webauthn", "T.com.microsoft.workplacejoin"]])
        XCTAssertEqual(lines(), ["Passkeys and Microsoft work sign-in don\u{2019}t work in a clone. Sign in another way."])
        try sign(app, ["keychain-access-groups": ["T.com.microsoft.workplacejoin"]])
        XCTAssertEqual(lines(), ["Microsoft work sign-in doesn\u{2019}t work in a clone. Sign in another way."])
        try sign(app, ["com.apple.developer.associated-domains": ["applinks:x.com"]])
        XCTAssertEqual(lines(), [])
        try sign(app, passkeys)
        XCTAssertFalse(lines(DiscordLauncher.bundleID).joined().contains("Passkeys"))
    }

    func testHelpersThatNeedTheMakerAreNamed() throws {
        let app = try example("Orchid")
        for (name, rights) in [("Orchid Voice", ["com.apple.security.application-groups": ["T.group"]]), ("Orchid Plain", ["com.apple.security.network.client": true])] as [(String, [String: Any])] {
            let folder = app.appending(path: "Contents/Resources")
            try TestBundles.directory(folder)
            try sign(try TestBundles.createSampleBundle(named: name, applicationID: "test." + UUID().uuidString, electron: false, in: folder), rights)
        }
        XCTAssertEqual(AppNotes.lines(for: app, applicationID: "test.clonely.orchid"), ["Orchid Voice may not work in a clone."])
        XCTAssertFalse(AppNotes.lines(for: app, applicationID: "com.openai.codex").joined().contains("Orchid Voice"))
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
