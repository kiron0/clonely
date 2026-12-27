import XCTest
@testable import ClonelyKit

final class CloneTransferTests: BundleTestCase {
    private let fm = FileManager.default
    private let password = "correct horse \u{E9}"

    private var root: URL { tmp.appendingPathComponent("Library/Application Support/Clonely") }
    private var backup: URL { tmp.appendingPathComponent("Fake Work.clonelybackup") }

    private func makeClone() throws -> Clone {
        let out = output
        let app = try TestBundles.createSampleBundle(named: "Fake", applicationID: "com.x.fake", electron: true, in: tmp)
        _ = try CloneBuilder(launcherTool: URL(fileURLWithPath: "/bin/ls")).installCopy(
            CloneSpec(name: "Fake Work", profileKey: "fake-work", originalApp: try SourceInspection.readSource(app)),
            artwork: .marked(.systemBlue), in: out)
        let clone = try XCTUnwrap(CloneStore.discoverProfiles(installFolder: out, userHome: tmp.path).first)
        let profileFolder = clone.browserData.deletingLastPathComponent()
        try put("cookies", at: "data/Network/Cookies", in: profileFolder)
        try put("settings", at: "data/config.json", in: profileFolder)
        try put("", at: "data/empty", in: profileFolder)
        try put("script", at: "codex-home/run.sh", in: profileFolder)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: profileFolder.appendingPathComponent("codex-home/run.sh").path)
        try put("junk", at: "data/Cache/f_1", in: profileFolder)
        try put("junk", at: "resync.lock", in: profileFolder)
        try put("kept", at: "data/resync.lock", in: profileFolder)
        try put("junk", at: "data/Partitions/one/GPUCache/f_1", in: profileFolder)
        try put("kept", at: "data/Partitions/one/Local Storage/x", in: profileFolder)
        try put("kept", at: "data/projects/Cache/x", in: profileFolder)
        try fm.createSymbolicLink(at: profileFolder.appendingPathComponent("data/link"), withDestinationURL: tmp)
        return clone
    }

    private func put(_ text: String, at path: String, in folder: URL) throws {
        let file = folder.appendingPathComponent(path)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func readFixture(_ path: String, in folder: URL) -> String? {
        try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
    }

    private func mode(_ url: URL) throws -> Int {
        try XCTUnwrap(try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }

    private func assertData(in folder: URL, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(readFixture("data/Network/Cookies", in: folder), "cookies", file: file, line: line)
        XCTAssertEqual(readFixture("data/config.json", in: folder), "settings", file: file, line: line)
        XCTAssertEqual(readFixture("data/empty", in: folder), "", file: file, line: line)
        XCTAssertEqual(readFixture("codex-home/run.sh", in: folder), "script", file: file, line: line)
        XCTAssertEqual(readFixture("data/projects/Cache/x", in: folder), "kept", file: file, line: line)
        XCTAssertEqual(readFixture("data/Partitions/one/Local Storage/x", in: folder), "kept", file: file, line: line)
        XCTAssertEqual(readFixture("data/resync.lock", in: folder), "kept", file: file, line: line)
        for path in ["resync.lock", "data/Cache", "data/Partitions/one/GPUCache", "data/link"] {
            XCTAssertNil(try? fm.attributesOfItem(atPath: folder.appendingPathComponent(path).path), path, file: file, line: line)
        }
        XCTAssertEqual(try mode(folder.appendingPathComponent("data")), 0o700, file: file, line: line)
        XCTAssertNotEqual(try mode(folder.appendingPathComponent("codex-home/run.sh")) & 0o100, 0, file: file, line: line)
    }

    private func open(_ file: URL, with password: String) throws -> OpenedBackup {
        try CloneBackup.open(file, password: password, in: TestBundles.temporaryWorkspace("\(name)-open"))
    }

    private func assertOpening(_ file: URL, with password: String, throws expected: CloneTransferError, line: UInt = #line) {
        XCTAssertThrowsError(try open(file, with: password), line: line) {
            XCTAssertEqual($0 as? CloneTransferError, expected, line: line)
        }
    }

    func testCopyKeepsDataAndLeavesOutCachesAndLinks() throws {
        let clone = try makeClone()
        let copy = root.appendingPathComponent("second")
        try CloneTransfer.copyData(from: clone.browserData.deletingLastPathComponent(), to: copy)
        try assertData(in: copy)
        try put("changed", at: "data/config.json", in: copy)
        XCTAssertEqual(readFixture("config.json", in: clone.browserData), "settings")
    }

    func testCopyOfACloneThatWasNeverOpenedIsEmpty() throws {
        let copy = root.appendingPathComponent("second")
        try CloneTransfer.copyData(from: root.appendingPathComponent("missing"), to: copy)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: copy.path), [])
    }

    func testBackupComesBackTheSame() throws {
        let clone = try makeClone()
        try CloneBackup.write(clone, password: password, to: backup, workRoot: root)
        XCTAssertEqual(try mode(backup), 0o600)
        let opened = try open(backup, with: password)
        XCTAssertEqual(opened.manifest.name, "Fake Work")
        XCTAssertEqual(opened.manifest.appBundleID, "com.x.fake")
        try assertData(in: opened.contents)
        XCTAssertEqual(opened.icon, .marked(.systemBlue, letter: ""))
        let extra = try fm.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix(CloneTransfer.workPrefix) }
        XCTAssertEqual(extra, [])
    }

    func testPasswordTypedWithAnotherKeyboardStillWorks() throws {
        try CloneBackup.write(try makeClone(), password: password, to: backup, workRoot: root)
        XCTAssertNoThrow(try open(backup, with: password.decomposedStringWithCanonicalMapping))
    }

    func testBackupKeepsItsIdentifierWhenRenamed() throws {
        let identifier = try CloneBackup.write(try makeClone(), password: password, to: backup, workRoot: root)
        let renamed = tmp.appendingPathComponent("other name.clonelybackup")
        try fm.moveItem(at: backup, to: renamed)
        XCTAssertEqual(CloneBackup.identifier(of: renamed), identifier)
        XCTAssertNoThrow(try open(renamed, with: password))
        let other = tmp.appendingPathComponent("photo.clonelybackup")
        try Data("not a backup".utf8).write(to: other)
        XCTAssertNil(CloneBackup.identifier(of: other))
        XCTAssertNil(CloneBackup.identifier(of: tmp.appendingPathComponent("missing")))
    }

    func testBackupHidesNamesAndContents() throws {
        try CloneBackup.write(try makeClone(), password: password, to: backup, workRoot: root)
        let data = try Data(contentsOf: backup)
        for secret in ["Fake", "cookies", "Cookies", "config.json", "com.x.fake"] {
            XCTAssertNil(data.range(of: Data(secret.utf8)), secret)
        }
    }

    func testWrongPasswordAndOtherFilesAreExplained() throws {
        try CloneBackup.write(try makeClone(), password: password, to: backup, workRoot: root)
        assertOpening(backup, with: "something else", throws: .wrongPassword)
        let other = tmp.appendingPathComponent("photo.clonelybackup")
        try Data("not a backup".utf8).write(to: other)
        assertOpening(other, with: password, throws: .notABackup)
        try Data().write(to: other)
        assertOpening(other, with: password, throws: .notABackup)
    }

    func testChangedOrCutOffBackupIsRefused() throws {
        let clone = try makeClone()
        let noise = Data((0..<3_000_000).map { _ in UInt8.random(in: 0...255) })
        try noise.write(to: clone.browserData.appendingPathComponent("noise"))
        try CloneBackup.write(clone, password: password, to: backup, workRoot: root)
        let original = try Data(contentsOf: backup)
        let broken = tmp.appendingPathComponent("broken.clonelybackup")
        try original.prefix(original.count / 2).write(to: broken)
        XCTAssertThrowsError(try open(broken, with: password)) { XCTAssertNotEqual($0 as? CloneTransferError, .notABackup) }
        var changed = original
        changed[original.count / 2] ^= 0xFF
        try changed.write(to: broken)
        assertOpening(broken, with: password, throws: .damagedBackup)
    }

    func testBackupWithALinkInsideIsRefused() throws {
        let folder = tmp.appendingPathComponent("evil")
        try put("{}", at: "manifest.json", in: folder)
        try fm.createSymbolicLink(at: folder.appendingPathComponent("contents"), withDestinationURL: tmp)
        try CloneBackup.encrypt(folder, password: password, identifier: UUID(), to: backup)
        assertOpening(backup, with: password, throws: .damagedBackup)
    }

    func testPathsCannotLeaveTheFolder() {
        for path in ["../x", "a/../../x", "/etc/x", "a//b", "./x", "a/\0b", ""] {
            XCTAssertNil(CloneBackup.destination(for: path, in: tmp), path)
        }
        XCTAssertEqual(CloneBackup.destination(for: "a/b", in: tmp)?.path, tmp.appendingPathComponent("a/b").path)
    }

    func testBackupIsDroppedWhenTheCloneOpensMeanwhile() throws {
        XCTAssertThrowsError(try CloneBackup.write(try makeClone(), password: password, to: backup, workRoot: root) { false }) {
            XCTAssertEqual($0 as? CloneTransferError, .openedMeanwhile("Fake Work"))
        }
        XCTAssertFalse(fm.fileExists(atPath: backup.path))
    }

    func testFileNameUsesTheDayOnThisMac() throws {
        let clone = try makeClone()
        let evening = Date(timeIntervalSince1970: 1_798_326_271)
        for (zone, day) in [("Asia/Dhaka", "2026-12-27"), ("UTC", "2026-12-26"), ("America/Los_Angeles", "2026-12-26")] {
            let name = CloneBackup.fileName(for: clone, date: evening, timeZone: try XCTUnwrap(TimeZone(identifier: zone)))
            XCTAssertEqual(name, "Fake Work \(day).clonelybackup", zone)
        }
    }

    func testFreeSpaceIsKnownOnDisksThatReportNoImportantSpace() {
        XCTAssertEqual(CloneBackup.freeSpace(important: 500, plain: 300), 500)
        XCTAssertEqual(CloneBackup.freeSpace(important: 0, plain: 300), 300)
        XCTAssertEqual(CloneBackup.freeSpace(important: nil, plain: 0), 0)
        XCTAssertNil(CloneBackup.freeSpace(important: 0, plain: nil))
    }

    func testFailedBackupKeepsTheOldFile() throws {
        let clone = try makeClone()
        try Data("old".utf8).write(to: backup)
        XCTAssertThrowsError(try CloneBackup.write(clone, password: password, to: backup, workRoot: root) { false })
        XCTAssertEqual(try Data(contentsOf: backup), Data("old".utf8))
        try CloneBackup.write(clone, password: password, to: backup, workRoot: root)
        XCTAssertNoThrow(try open(backup, with: password))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: tmp.path).filter { $0.hasPrefix(".") }, [])
    }

    func testBackupFromANewerOriginalIsRefused() throws {
        let manifest = BackupManifest(format: 1, name: "A", sourceTitle: "Fake", appBundleID: "x", releaseNumber: "2.0 (20)",
                                      icon: "original", date: Date())
        XCTAssertNoThrow(try CloneBackup.validateRestore(manifest, installedVersion: "2.0 (20)"))
        XCTAssertNoThrow(try CloneBackup.validateRestore(manifest, installedVersion: "3.0 (30)"))
        XCTAssertThrowsError(try CloneBackup.validateRestore(manifest, installedVersion: "1.0 (10)")) {
            XCTAssertEqual($0 as? CloneTransferError, .originalTooOld(app: "Fake", version: "2.0"))
        }
    }

    func testNewSlugsNeverReuseLeftoverData() throws {
        try put("old", at: "fake-work/data/x", in: root)
        let taken = CloneTransfer.reservedProfileKeys(in: root, clones: [])
        XCTAssertEqual(ProfileKey.allocate(for: "Fake Work", reserving: taken), "fake-work-2")
    }

    func testRestoredNameStaysUnlessItIsTaken() {
        XCTAssertEqual(CloneNaming.available("Claude Work", existing: ["Claude"]), "Claude Work")
        XCTAssertEqual(CloneNaming.available("Claude Work", existing: ["claude work"]), "Claude Work 2")
        XCTAssertEqual(CloneNaming.available("Claude Work", existing: ["Claude Work", "Claude Work 2"]), "Claude Work 3")
    }

    func testOriginalIsFoundByItsIdentityAndNeverInTheTrash() throws {
        let trash = tmp.appendingPathComponent(".Trash")
        let trashed = try TestBundles.createSampleBundle(named: "Fake", applicationID: "com.x.fake", electron: true, in: trash)
        let other = try TestBundles.createSampleBundle(named: "Other", applicationID: "com.x.other", electron: true, schemes: [], in: tmp)
        XCTAssertNil(InstalledApps.findSource(applicationID: "com.x.fake", among: [trashed, other]))
        let app = try TestBundles.createSampleBundle(named: "Fake", applicationID: "com.x.fake", electron: true, in: tmp)
        XCTAssertEqual(InstalledApps.findSource(applicationID: "com.x.fake", among: [trashed, other, app]), app)
    }

    func testOnlyOldWorkFoldersAreRemoved() throws {
        let folder = root.appendingPathComponent("\(CloneTransfer.workPrefix)x")
        try put("x", at: "a", in: folder)
        try put("x", at: "kept/data/a", in: root)
        CloneTransfer.removeAbandonedWork(in: root)
        XCTAssertTrue(fm.fileExists(atPath: folder.path))
        CloneTransfer.removeAbandonedWork(in: root, now: Date().addingTimeInterval(4000))
        XCTAssertFalse(fm.fileExists(atPath: folder.path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("kept/data/a").path))
    }

    func testLinksThatStayInsideTheCloneAreCopiedAsFiles() throws {
        let clone = try makeClone()
        let source = clone.browserData.deletingLastPathComponent()
        try put("skill", at: "claude-config/plugins/shared/SKILL.md", in: source)
        try put("outside", at: "secret.txt", in: tmp)
        let plugins = source.appendingPathComponent("claude-config/plugins")
        try fm.createSymbolicLink(atPath: plugins.appendingPathComponent("SKILL.md").path, withDestinationPath: "shared/SKILL.md")
        try fm.createSymbolicLink(atPath: plugins.appendingPathComponent("folder").path, withDestinationPath: "shared")
        try fm.createSymbolicLink(atPath: plugins.appendingPathComponent("shared/loop").path, withDestinationPath: "..")
        try fm.createSymbolicLink(atPath: plugins.appendingPathComponent("gone").path, withDestinationPath: "missing")
        try fm.createSymbolicLink(at: plugins.appendingPathComponent("outside"), withDestinationURL: tmp.appendingPathComponent("secret.txt"))
        try fm.createSymbolicLink(atPath: source.appendingPathComponent("user-data").path, withDestinationPath: "data")

        let copy = root.appendingPathComponent("copy")
        try CloneTransfer.copyData(from: source, to: copy)
        try CloneBackup.write(clone, password: password, to: backup, workRoot: root)
        try CloneTransfer.withWorkFolder(in: root) { work in
            let restored = try CloneBackup.open(backup, password: password, in: work).contents
            for folder in [copy, restored] {
                XCTAssertEqual(readFixture("claude-config/plugins/SKILL.md", in: folder), "skill")
                XCTAssertEqual(readFixture("claude-config/plugins/folder/SKILL.md", in: folder), "skill")
                for path in ["shared/loop", "folder/loop", "gone", "outside"] {
                    XCTAssertFalse(fm.fileExists(atPath: folder.appendingPathComponent("claude-config/plugins/\(path)").path), path)
                }
                XCTAssertFalse(fm.fileExists(atPath: folder.appendingPathComponent("user-data").path))
                XCTAssertNil(try? fm.destinationOfSymbolicLink(atPath: folder.appendingPathComponent("claude-config/plugins/SKILL.md").path))
            }
        }
    }

    func testSettingsOfACopyPointToItsOwnFolder() throws {
        let copy = root.appendingPathComponent("copy")
        let old = "/Users/someone/Library/Application Support/Clonely/studio"
        let escaped = old.replacingOccurrences(of: "/", with: "\\/")
        let texts = [
            "claude-config/plugins/installed_plugins.json": "{\"a\":\"\(old)/claude-config/x\",\"b\":\"\(old)-2/x\"}",
            "claude-config/settings.json": "{\"a\":\"\(escaped)\\/claude-config\"}",
            "claude-config/.claude.json": "{\"a\":\"\(old)/claude-config\"}",
            "codex-home/config.toml": "a = \"\(old)/codex-home\"",
            "data/config.json": "\(old)/data",
        ]
        for (path, text) in texts { try put(text, at: path, in: copy) }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.appendingPathComponent("claude-config/.claude.json").path)
        try CloneTransfer.redirectPaths(in: copy, from: old)

        let new = copy.path
        XCTAssertEqual(readFixture("claude-config/plugins/installed_plugins.json", in: copy),
                       "{\"a\":\"\(new)/claude-config/x\",\"b\":\"\(old)-2/x\"}")
        XCTAssertEqual(readFixture("claude-config/settings.json", in: copy),
                       "{\"a\":\"\(new.replacingOccurrences(of: "/", with: "\\/"))\\/claude-config\"}")
        XCTAssertEqual(readFixture("claude-config/.claude.json", in: copy), "{\"a\":\"\(new)/claude-config\"}")
        XCTAssertEqual(readFixture("codex-home/config.toml", in: copy), "a = \"\(new)/codex-home\"")
        XCTAssertEqual(readFixture("data/config.json", in: copy), "\(old)/data")
        let mode = try fm.attributesOfItem(atPath: copy.appendingPathComponent("claude-config/.claude.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    func testBackupRemembersTheFolderItCameFrom() throws {
        let clone = try makeClone()
        try CloneBackup.write(clone, password: password, to: backup, workRoot: root)
        try CloneTransfer.withWorkFolder(in: root) { work in
            let opened = try CloneBackup.open(backup, password: password, in: work)
            XCTAssertEqual(opened.manifest.folder, clone.browserData.deletingLastPathComponent().path)
        }
    }

    func testFoldersWithoutAnythingSpecialKeepEveryFile() throws {
        let source = tmp.appendingPathComponent("many")
        for index in 0..<30 { try put("\(index)", at: "claude-config/projects/p\(index % 3)/f\(index).jsonl", in: source) }
        try put("junk", at: "claude-config/projects/p1/.DS_Store", in: source)
        try fm.createSymbolicLink(at: source.appendingPathComponent("claude-config/projects/p2/out"), withDestinationURL: tmp)
        let copy = root.appendingPathComponent("many")
        try CloneTransfer.copyData(from: source, to: copy)
        for index in 0..<30 { XCTAssertEqual(readFixture("claude-config/projects/p\(index % 3)/f\(index).jsonl", in: copy), "\(index)") }
        for path in ["p1/.DS_Store", "p2/out"] { XCTAssertFalse(fm.fileExists(atPath: copy.appendingPathComponent("claude-config/projects/\(path)").path), path) }
        XCTAssertEqual(try fm.attributesOfItem(atPath: copy.path)[.posixPermissions] as? Int, 0o700)
        try put("new", at: "claude-config/projects/p0/f0.jsonl", in: copy)
        XCTAssertEqual(readFixture("claude-config/projects/p0/f0.jsonl", in: source), "0")
    }

    func testHalfReplacedChatGPTHelpersStayOutOfCopies() throws {
        let source = tmp.appendingPathComponent("chatgpt")
        for path in ["codex-home/computer-use/.refresh-a1/previous.app/x", "codex-home/skydive/.refresh-b2/Skydive.app/x",
                     "codex-home/computer-use/config.json", "codex-home/projects/.refresh-notes/x"] { try put("x", at: path, in: source) }
        let copy = root.appendingPathComponent("chatgpt")
        try CloneTransfer.copyData(from: source, to: copy)
        XCTAssertNil(readFixture("codex-home/computer-use/.refresh-a1/previous.app/x", in: copy))
        XCTAssertNil(readFixture("codex-home/skydive/.refresh-b2/Skydive.app/x", in: copy))
        XCTAssertEqual(readFixture("codex-home/computer-use/config.json", in: copy), "x")
        XCTAssertEqual(readFixture("codex-home/projects/.refresh-notes/x", in: copy), "x")
    }
}
