import XCTest
@testable import ClonelyKit

final class ClaudeCodeTests: BundleTestCase {
    private var shared: URL { tmp.appending(path: ".claude") }

    private func put(_ text: String, at path: String) throws {
        let file = tmp.appending(path: path)
        try TestBundles.directory(file.deletingLastPathComponent())
        try Data(text.utf8).write(to: file)
    }

    private func text(_ path: String, in folder: URL) -> String? {
        try? String(contentsOf: folder.appending(path: path), encoding: .utf8)
    }

    private func clone(revision: String? = "11", app: String = ClaudeCode.bundleID, opened: Bool = true) throws -> Clone {
        let data = CloneData.browserFolder(profileKey: "work", userHome: tmp.path)
        if opened { try CloneData.prepare(data) }
        return Clone(installedBundle: output.appending(path: "Work.app"), name: "Work", profileKey: "work", sourceID: app,
                     sourcePath: "/Applications/Claude.app", linkSchemes: [], browserData: data, copiedRelease: nil, bootstrapRevision: revision)
    }

    private func fillSharedFolder() throws {
        try put("rules", at: ".claude/CLAUDE.md")
        try put("history", at: ".claude/projects/one/session.jsonl")
        try put("secret", at: ".claude/.credentials.json")
        try put(#"{"stale": true}"#, at: ".claude/.claude.json")
        try put(#"{"oauthAccount": {"emailAddress": "a@example.com"}, "projects": {"x": 1}}"#, at: ".claude.json")
        try put(#"{"path": "\#(shared.path)/plugins/cache/tool"}"#, at: ".claude/plugins/installed_plugins.json")
        try put("skill", at: "dotfiles/skill/SKILL.md")
        try TestBundles.directory(shared.appending(path: "skills"))
        try files.createSymbolicLink(at: shared.appending(path: "skills/mine"), withDestinationURL: tmp.appending(path: "dotfiles/skill"))
        try files.createSymbolicLink(atPath: shared.appending(path: "skills/rules").path, withDestinationPath: "../CLAUDE.md")
        try files.createSymbolicLink(atPath: shared.appending(path: "gone").path, withDestinationPath: "/missing/file")
    }

    private func snapshot() throws -> [String: Data] {
        var contents: [String: Data] = [:]
        for case let path as String in files.enumerator(atPath: tmp.path) ?? .init() where !path.hasPrefix("Library") {
            contents[path] = (try? Data(contentsOf: tmp.appending(path: path))) ?? Data()
        }
        return contents
    }

    func testClonesUseTheirOwnClaudeCodeFolder() throws {
        let root = CloneData.profileRoot(tmp.path).appending(path: "work")
        let session = ElectronSession(sourceID: ClaudeCode.bundleID, browserData: root.appending(path: "data"))
        XCTAssertEqual(session.profileEnvironment(for: tmp) { _ in false }, ["CLAUDE_CONFIG_DIR": root.path + "/claude-config"])
    }

    func testAnExistingCloneKeepsWhatItHadWithoutTheSignIn() throws {
        try fillSharedFolder()
        let before = try snapshot()
        let folder = try XCTUnwrap(ClaudeCode.carryOver(to: clone(), userHome: tmp.path))
        XCTAssertEqual(text("CLAUDE.md", in: folder), "rules")
        XCTAssertEqual(text("projects/one/session.jsonl", in: folder), "history")
        XCTAssertNil(text(".credentials.json", in: folder))
        let state = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: ".claude.json"))) as? [String: Any])
        XCTAssertEqual(Set(state.keys), ["projects"])
        XCTAssertEqual(text("plugins/installed_plugins.json", in: folder), #"{"path": "\#(folder.path)/plugins/cache/tool"}"#)
        XCTAssertEqual(try snapshot(), before, "the original is only read")
        XCTAssertEqual(try files.contentsOfDirectory(atPath: folder.deletingLastPathComponent().path).sorted(), ["claude-config", "data"])
    }

    func testChangesInTheCopyNeverReachTheOriginalThroughLinks() throws {
        try fillSharedFolder()
        let folder = try XCTUnwrap(ClaudeCode.carryOver(to: clone(), userHome: tmp.path))
        XCTAssertNil(try? files.destinationOfSymbolicLink(atPath: folder.appending(path: "skills/mine").path))
        XCTAssertEqual(try files.destinationOfSymbolicLink(atPath: folder.appending(path: "skills/rules").path), "../CLAUDE.md")
        XCTAssertNil(try? files.attributesOfItem(atPath: folder.appending(path: "gone").path))
        for path in ["skills/mine/SKILL.md", "skills/rules"] {
            let handle = try FileHandle(forWritingTo: folder.appending(path: path))
            try handle.truncate(atOffset: 0)
            try handle.close()
        }
        XCTAssertEqual(text("dotfiles/skill/SKILL.md", in: tmp), "skill")
        XCTAssertEqual(text("CLAUDE.md", in: shared), "rules")
    }

    func testNothingIsCarriedOverForNewSeparateOrOtherClones() throws {
        try fillSharedFolder()
        XCTAssertNil(try ClaudeCode.carryOver(to: clone(opened: false), userHome: tmp.path))
        XCTAssertNil(try ClaudeCode.carryOver(to: clone(revision: "13"), userHome: tmp.path))
        XCTAssertNil(try ClaudeCode.carryOver(to: clone(app: "test.other"), userHome: tmp.path))
        XCTAssertNotNil(try ClaudeCode.carryOver(to: clone(revision: nil), userHome: tmp.path))
        XCTAssertNil(try ClaudeCode.carryOver(to: clone(), userHome: tmp.path), "only once")
    }

    func testCloneOfSomeoneWithoutClaudeCodeStartsEmpty() throws {
        XCTAssertNil(try ClaudeCode.carryOver(to: clone(), userHome: tmp.path))
    }
}
