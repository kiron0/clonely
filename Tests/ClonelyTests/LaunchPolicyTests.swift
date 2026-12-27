import XCTest
@testable import ClonelyKit

final class LaunchPolicyTests: XCTestCase {
    private typealias Policy = LaunchPolicy
    private typealias Key = ClonelyPlistKey
    private let base = URL(fileURLWithPath: "/Applications/Lantern.app")
    private let profile = CloneData.browserFolder(profileKey: "client-a", userHome: "/Users/qa")

    func testLegacyAndCurrentMetadata() throws {
        var fields = [Key.sourceID: "test.lantern", Key.cloneSlug: "client-a", Key.sourcePath: base.path]
        for required in fields.keys {
            XCTAssertNil(LaunchManifest(metadata: fields.filter { $0.key != required }))
        }
        let old = try XCTUnwrap(LaunchManifest(metadata: fields))
        XCTAssertEqual(old.name, old.profileKey)
        XCTAssertNil(old.sourceBinary)
        XCTAssertNil(old.copiedRelease)
        fields[Key.cloneName] = "Client A"
        fields[Key.sourceBinary] = "light"
        fields[Key.copiedRelease] = "4.1 (51)"
        let parsed = try XCTUnwrap(LaunchManifest(metadata: fields))
        XCTAssertEqual(parsed, LaunchManifest(sourceID: "test.lantern", sourcePath: base.path, sourceBinary: "light",
                                              profileKey: "client-a", name: "Client A", copiedRelease: "4.1 (51)"))
        for invalid in ["", "..", "../client", "a/b", "a\n"] {
            fields[Key.cloneSlug] = invalid
            XCTAssertNil(LaunchManifest(metadata: fields))
        }
    }

    func testLaunchFlagsAndPrivateFolders() {
        let directory = "/Users/qa/Library/Application Support/Clonely/client-a"
        XCTAssertEqual(profile.path, directory + "/data")
        let standard = ["/My App/light", "--user-data-dir=\(directory)/data", "--use-mock-keychain"]
        let compass = ["com.mongodb.compass.beta", "com.mongodb.compass", "com.mongodb.compass.readonly"]
        for id in compass + ["test.lantern", "com.mongodb.compassionate", "com.microsoft.VSCodeInsiders"] {
            let flags = ElectronSession(sourceID: id, browserData: profile).commandLine(executable: standard[0])
            let extra = compass.contains(id) ? ["--ignore-additional-command-line-flags"] : []
            XCTAssertEqual(flags, standard + extra, id)
        }
        for (id, cli) in [("com.openai.codex", false), ("test.lantern", true), ("test.lantern", false)] {
            let vars = ElectronSession(sourceID: id, browserData: profile).profileEnvironment(for: base) {
                cli && $0 == self.base.path + "/Contents/Resources/codex-cli"
            }
            XCTAssertEqual(vars, cli || id == "com.openai.codex" ? ["CODEX_HOME": directory + "/codex-home"] : [:])
        }
    }

    func testResolutionPrefersLiveRegistrationAndRecoversFromStalePaths() {
        let saved = "/opt/old.app"
        for registered in [base, nil] {
            for disk in [[saved], [base.path, saved], [], [base.path]] {
                let located = Policy.locateSource(registration: registered, savedPath: saved, fileExists: disk.contains)
                let preferred = registered != nil && disk.contains(base.path)
                XCTAssertEqual(located?.path, preferred ? base.path : (disk.contains(saved) ? saved : nil))
            }
        }
    }

    func testReleaseOrderingIsSymmetric() {
        let upgrades = [
            ("1.2 (1)", "1.3 (2)"), ("1.2 (3)", "1.2 (4)"), ("1.2.7", "1.10.0"),
            ("26.1028.2 (26.1028.2)", "26.1029.61310 (26.1029.61310)"), ("1.3 (22)", "1.3.1 (1)"),
            ("1.1 (999)", "1.2 (1)"), ("(42)", "(43)"), ("1.9 (90)", "2-beta (100)"),
            ("1.4 (44)", "1.4b (45)"), ("2-rc1 (3)", "2-rc2 (4)"), ("1.2.0 (5)", "1.2 (7)")
        ]
        for (low, high) in upgrades {
            XCTAssertEqual(Policy.compareReleases(savedRelease: low, installed: high), .sourceNewer, high)
            XCTAssertEqual(Policy.compareReleases(savedRelease: high, installed: low), .sourceOlder, low)
        }
    }

    func testMissingVersionsAndIncomparableLabels() {
        for value in ["2.4 (7)", "(28)", nil] {
            for next in [value, nil] {
                XCTAssertEqual(Policy.compareReleases(savedRelease: value, installed: next), .inSync)
                XCTAssertEqual(Policy.compareReleases(savedRelease: next, installed: value), .inSync)
            }
        }
        let unknown = [("", "1.0 (100)"), ("1-beta (7)", "1 (7)"), ("1 (a)", "1 (b)"),
                       ("2.0 (1)", "2 (1.0)"), ("2-rc (a)", "3-rc (b)"), ("2-rc", "1"),
                       ("1-rc (23)", "2-rc (23)"), ("2 (1)", "2.0 (1)")]
        for (a, b) in unknown {
            XCTAssertEqual(Policy.compareReleases(savedRelease: a, installed: b), .incomparable)
            XCTAssertEqual(Policy.compareReleases(savedRelease: b, installed: a), .incomparable)
        }
    }

    func testBuildParsingAndZeroPadding() throws {
        for (text, release, build) in [("3.0 (22)", [3, 0], [22]), ("7.110.4", [7, 110, 4], []), ("(36)", [], [36])] {
            let parsed = try XCTUnwrap(BundleVersion(text))
            XCTAssertEqual(parsed.short, release)
            XCTAssertEqual(parsed.build, build)
        }
        for invalid in ["", "4.2.x", "3..1", "v2.0", ".2", "1."] { XCTAssertNil(BundleVersion(invalid)) }
        let first = try XCTUnwrap(BundleVersion("3.1 (2)"))
        let second = try XCTUnwrap(BundleVersion("3.1.0 (2.0)"))
        XCTAssertEqual(first, second)
        XCTAssertFalse(first < second)
        XCTAssertNotEqual(first, BundleVersion("3.1 (3)"))
    }

    func testMissingBinaryAndRollbackMatrix() {
        for change: Policy.SourceDelta in [.sourceNewer, .inSync, .incomparable, .sourceOlder] {
            let automatic = change == .sourceNewer || change == .incomparable
            XCTAssertEqual(change.requiresRefresh, automatic)
            for accepted in [true, false] {
                let intact: Policy.StartupDecision = change == .sourceOlder && !accepted ? .confirmRollback : (automatic ? .recreateCopy : .openCopy)
                XCTAssertEqual(Policy.startupDecision(change: change, missingExecutable: false, consented: accepted), intact)
                XCTAssertEqual(Policy.startupDecision(change: change, missingExecutable: true, consented: accepted),
                               change == .sourceOlder ? .confirmOlderSource : .recreateCopy)
            }
        }
        let receipt = Policy.rollbackReceipt(savedRelease: "5", installed: "2")
        XCTAssertEqual(receipt, "5 -> 2")
        XCTAssertNotEqual(receipt, Policy.rollbackReceipt(savedRelease: "6", installed: "2"))
        XCTAssertNotEqual(receipt, Policy.rollbackReceipt(savedRelease: "5", installed: "1"))
    }

    func testChatGPTDoesNotReplaceHelpersThatMacOSProtects() {
        func flags(_ id: String, hasCodex: Bool = false) -> [String: String] {
            ElectronSession(sourceID: id, browserData: base).launchFlags(for: base) { _ in hasCodex }
        }
        let skip = ["CODEX_ELECTRON_SKIP_COMPUTER_USE_CANONICAL_REFRESH": "1"]
        XCTAssertEqual(flags("com.openai.codex"), skip)
        XCTAssertEqual(flags("com.x.other", hasCodex: true), skip)
        XCTAssertEqual(flags("com.microsoft.VSCode"), [:])
        XCTAssertEqual(flags("com.anthropic.claudefordesktop"), [:])
    }
}
