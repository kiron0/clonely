import CryptoKit
import XCTest
@testable import ClonelyKit

final class LauncherRevisionTests: BundleTestCase {
    private let reviewed = "efa122a0b5b1415c6e3f7b1a0a2701a0fdc836edeb74a21721e97490a8c375a9"

    func testEmbeddedLauncherSourcesHaveBeenReviewed() throws {
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../..").standardizedFileURL
        let core = package.appending(path: "Sources/Clonely/Core")
        let appOnly: Set<String> = [
            "CloneEdit", "ClonelyConfig", "NotificationService", "RunningMonitor", "ShortcutManager",
            "ReleaseLookup", "ReleaseMonitor", "UpdateHandover", "UpdateInstaller", "UpdateSession", "CloneFilter", "Changelog", "CloneCatalog", "Diagnostics",
            "Shortcut", "CloneTransfer", "BackupKeychain", "PasswordRule",
            "FirstClonePrompt", "KeptData", "MenuNavigation", "MenuPlacement", "AppNotes", "SignedRights"
        ]
        let inputs = try ["Helpers", "Models", "Services", "Launcher"].flatMap { folder in
            try files.contentsOfDirectory(at: core.appending(path: folder), includingPropertiesForKeys: [])
        }.filter { $0.pathExtension == "swift" && !appOnly.contains($0.deletingPathExtension().lastPathComponent) }
        XCTAssertTrue(inputs.contains { $0.lastPathComponent == "main.swift" })
        var bytes = Data()
        for input in inputs.sorted(by: { $0.path < $1.path }) {
            let relative = input.pathComponents.suffix(2).joined(separator: "/")
            bytes.append(contentsOf: relative.utf8)
            bytes.append(0)
            bytes.append(try Data(contentsOf: input))
            bytes.append(0)
        }
        let fingerprint = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(fingerprint, reviewed, "Review launcher changes and raise LauncherRevision.current for runtime changes before recording the new digest.")
        XCTAssertGreaterThan(try XCTUnwrap(Int(LauncherRevision.current)), 0)
    }

    func testSelfRebuildKeepsItsActualRevisionAndScanReportsIt() throws {
        let source = try example()
        let job = CloneSpec(name: "Studio", profileKey: "studio", originalApp: try SourceInspection.readSource(source))
        let first = try builder.installCopy(job, artwork: .marked(.systemOrange), in: output)
        XCTAssertEqual(try metadata(first)[ClonelyPlistKey.bootstrapRevision] as? String, LauncherRevision.current)
        XCTAssertEqual(library.first?.bootstrapRevision, LauncherRevision.current)
        for revision in [LauncherRevision.current, "2", nil] {
            let binary = first.appending(path: "Contents/MacOS/clonely-launcher")
            let embeddedBuilder = CloneBuilder(launcherTool: binary, bootstrapRevision: revision)
            let app = try embeddedBuilder.installCopy(job, artwork: .reuseArtwork, in: output)
            XCTAssertEqual(try XCTUnwrap(LaunchManifest.read(at: app)).bootstrapRevision, revision)
            XCTAssertEqual(try XCTUnwrap(library.first).bootstrapRevision, revision)
        }
    }

    func testRevisionSelectionAndRunningApps() throws {
        let source = try example()
        _ = try install(source)
        let prototype = try XCTUnwrap(library.first)
        let cases: [(String, String?)] = [("ready", "1"), ("running", "2"), ("old", nil), ("current", "3"), ("error", "2")]
        let installed = cases.map { key, revision in
            Clone(installedBundle: prototype.installedBundle, name: key, profileKey: key, sourceID: prototype.sourceID,
                  sourcePath: source.path, linkSchemes: [], browserData: prototype.browserData, copiedRelease: nil, bootstrapRevision: revision)
        }
        for current in ["3", nil] {
            let result = LauncherBatch.schedule(clones: installed, installedRevision: current, excluding: ["error"]) { $0.profileKey == "running" }
            XCTAssertEqual(result.readyProfiles.map(\.profileKey), current == nil ? [] : ["ready", "old"])
            XCTAssertEqual(result.deferredProfiles.map(\.profileKey), current == nil ? [] : ["running"])
        }
    }
}
