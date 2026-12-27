import AppKit
import XCTest
@testable import ClonelyKit

final class DiscordLauncherTests: BundleTestCase {
    private func sample() throws -> URL {
        let app = try TestBundles.createSampleBundle(named: "Discord", applicationID: "com.hnc.Discord", electron: false,
                                                  schemes: ["discord"], in: tmp)
        let contents = app.appending(path: "Contents")
        try TestBundles.directory(contents.appending(path: "Resources"))
        try TestBundles.directory(contents.appending(path: "Helpers"))
        try files.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: contents.appending(path: "Helpers/updater_bootstrap"))
        let config = "channel = \"stable\"\nexecutable = \"Discord\"\nversion = \"0.1.3\""
        try Data(config.utf8).write(to: contents.appending(path: "Resources/launcher.conf"))
        return app
    }

    func testOnlyStableLauncherQualifiesAndKeepsExistingSafeguards() throws {
        let app = try sample()
        let contents = app.appending(path: "Contents")
        XCTAssertFalse(SourceInspection.containsElectron(app))
        XCTAssertEqual(InstalledApps.supported(in: [tmp]).map { $0.resolvingSymlinksInPath().path }, [app.resolvingSymlinksInPath().path])
        XCTAssertTrue(try SourceInspection.readSource(app).linkSchemes.isEmpty)
        let fields = try metadata(app)
        for (key, value) in [("CFBundleIdentifier", "com.hnc.DiscordPTB"), ("CFBundleExecutable", "Other")] {
            var invalid = fields
            invalid[key] = value
            try TestBundles.save(invalid, in: contents)
            XCTAssertThrowsError(try SourceInspection.readSource(app))
        }
        try TestBundles.save(fields, in: contents)
        let config = contents.appending(path: "Resources/launcher.conf")
        let original = try Data(contentsOf: config)
        try Data("channel = \"canary\"\nexecutable = \"Discord\"".utf8).write(to: config)
        XCTAssertThrowsError(try SourceInspection.readSource(app))
        try original.write(to: config)
        try files.removeItem(at: contents.appending(path: "Helpers/updater_bootstrap"))
        XCTAssertThrowsError(try SourceInspection.readSource(app))
    }

    func testQuarantineAndStoreReceiptStillBlockDiscord() throws {
        let app = try sample()
        let value = "0181;00000000;Safari;"
        XCTAssertEqual(setxattr(app.path, "com.apple.quarantine", value, value.utf8.count, 0, 0), 0)
        XCTAssertThrowsError(try SourceInspection.readSource(app)) {
            XCTAssertEqual($0 as? SourceInspectionError, .notYetOpened("Discord"))
        }
        let receipt = app.appending(path: "Contents/_MASReceipt")
        try TestBundles.directory(receipt)
        try Data().write(to: receipt.appending(path: "receipt"))
        XCTAssertThrowsError(try SourceInspection.readSource(app)) {
            XCTAssertEqual($0 as? SourceInspectionError, .appStore("Discord"))
        }
    }

    func testClientMatchingAndSourceLookupIgnoreOtherProfilesAndDownloads() throws {
        let source = try sample()
        let one = tmp.appending(path: "one/data")
        let two = tmp.appending(path: "two/data")
        let runtime = one.appending(path: "discord/app-0.0.429/Discord.app")
        let nested = one.appending(path: "discord/app-0.0.429/launcher/Discord.app")
        try TestBundles.directory(nested.deletingLastPathComponent())
        try files.copyItem(at: source, to: nested)
        XCTAssertTrue(DiscordLauncher.ownsClient(runtime, in: one))
        XCTAssertTrue(DiscordLauncher.ownsClient(one.appending(path: "discord/phoenix-2.0.1/Discord.app"), in: one))
        for other in [source, nested, two.appending(path: "discord/app-0.0.429/Discord.app"),
                      one.appending(path: "discord/app-0.0.429/Discord Helper.app")] {
            XCTAssertFalse(DiscordLauncher.ownsClient(other, in: one))
        }
        XCTAssertFalse(DiscordLauncher.recognizes(nested))
        XCTAssertEqual(InstalledApps.findSource(applicationID: DiscordLauncher.bundleID, among: [nested, source]), source)
        XCTAssertEqual(LaunchPolicy.locateSource(registration: runtime, savedPath: source.path, sourceID: DiscordLauncher.bundleID,
                                                fileExists: files.fileExists(atPath:))?.path, source.path)
    }

    private func makeClone(of source: URL) throws -> URL {
        let launcher = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appending(path: ClonePlist.bootstrapName)
        let job = CloneSpec(name: "Studio", profileKey: "studio", originalApp: try SourceInspection.readSource(source))
        return try CloneBuilder(launcherTool: launcher).installCopy(job, artwork: .marked(.systemPurple), in: output)
    }

    private func open(_ copy: URL) throws {
        let task = Process()
        task.executableURL = copy.appending(path: "Contents/MacOS/clonely-launcher")
        task.environment = ["HOME": tmp.path, "DISCORD_USER_DATA_DIR": "/wrong"]
        try task.run()
        task.waitUntilExit()
        XCTAssertEqual(task.terminationStatus, 0)
    }

    private func waitUntil(_ condition: () -> Bool) -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        return true
    }

    func testLauncherSettingsAreReadWhateverTheirFormatting() throws {
        let app = try sample()
        let config = app.appending(path: "Contents/Resources/launcher.conf")
        for text in ["channel=\"stable\"\nexecutable=\"Discord\"", "channel = 'stable'\r\nexecutable = 'Discord'",
                     "# launcher\nchannel = \"stable\" # default\n  executable  =  \"Discord\""] {
            try Data(text.utf8).write(to: config)
            XCTAssertNoThrow(try SourceInspection.readSource(app), text)
        }
        for text in ["", "# channel = \"stable\"\nexecutable = \"Discord\"", "channel = \"ptb\"\nexecutable = \"Discord\""] {
            try Data(text.utf8).write(to: config)
            XCTAssertThrowsError(try SourceInspection.readSource(app), text)
        }
    }

    func testUnknownDiscordVersionsAreNotClonedAndSayWhy() throws {
        let folder = tmp.appending(path: "Older")
        try TestBundles.directory(folder)
        let older = try TestBundles.createSampleBundle(named: "Discord", applicationID: DiscordLauncher.bundleID, electron: true, in: folder)
        XCTAssertThrowsError(try SourceInspection.readSource(older)) {
            XCTAssertEqual($0 as? SourceInspectionError, .olderDiscord)
            XCTAssertTrue(PlainLanguage.explain($0).contains("Download Discord again"))
        }
        let unknown = try sample()
        try Data("format = 2".utf8).write(to: unknown.appending(path: "Contents/Resources/launcher.conf"))
        XCTAssertThrowsError(try SourceInspection.readSource(unknown)) {
            XCTAssertEqual($0 as? SourceInspectionError, .unsupportedDiscord)
            XCTAssertTrue(PlainLanguage.explain($0).contains("Update Discord"))
        }
    }

    func testExistingClonesStillOpenWhenTheLauncherChanges() throws {
        let source = try sample()
        let copy = try makeClone(of: source)
        try Data("format = 2".utf8).write(to: source.appending(path: "Contents/Resources/launcher.conf"))
        try TestBundles.changeSampleRelease(of: source, short: "2.0", build: "200")
        XCTAssertThrowsError(try SourceInspection.readSource(source))
        let client = tmp.appending(path: "studio/data/discord/app-1.0/Discord.app")
        try TestBundles.directory(client.deletingLastPathComponent())
        try files.copyItem(at: source, to: client)
        for (registered, saved) in [(client, source), (source, tmp.appending(path: "Moved.app"))] {
            XCTAssertEqual(LaunchPolicy.locateSource(registration: registered, savedPath: saved.path, sourceID: DiscordLauncher.bundleID,
                                                    fileExists: files.fileExists(atPath:))?.path, source.path)
        }
        XCTAssertNil(LaunchPolicy.locateSource(registration: client, savedPath: "/missing/Discord.app", sourceID: DiscordLauncher.bundleID,
                                               fileExists: files.fileExists(atPath:)))
        try open(copy)
        XCTAssertTrue(files.fileExists(atPath: output.appending(path: "args.txt").path))
    }

    func testOpeningARunningCloneBringsBackItsClosedWindow() throws {
        let copy = try makeClone(of: try sample())
        let profile = try XCTUnwrap(library.first).browserData
        let client = profile.appending(path: "discord/app-1.0/Discord.app")
        let (started, reopened) = (tmp.appending(path: "started"), tmp.appending(path: "reopened"))
        try TestBundles.createReopenProbe(at: client, applicationID: DiscordLauncher.bundleID, started: started, reopened: reopened)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: client, configuration: configuration)
        defer { CloneRuntime.discordClients(in: profile).forEach { $0.forceTerminate() } }
        XCTAssertTrue(waitUntil { files.fileExists(atPath: started.path) && !CloneRuntime.discordClients(in: profile).isEmpty })
        let running = CloneRuntime.discordClients(in: profile).map(\.processIdentifier)
        XCTAssertFalse(files.fileExists(atPath: reopened.path))
        try open(copy)
        XCTAssertTrue(waitUntil { files.fileExists(atPath: reopened.path) })
        XCTAssertEqual(CloneRuntime.discordClients(in: profile).map(\.processIdentifier), running)
        XCTAssertFalse(files.fileExists(atPath: output.appending(path: "args.txt").path))
    }

    func testLauncherRunsWithPrivateDiscordStorage() throws {
        let source = try sample()
        let binary = source.appending(path: "Contents/MacOS/Discord")
        let script = try String(contentsOf: binary, encoding: .utf8) + "\necho \"$DISCORD_USER_DATA_DIR\" > \"$root/discord.txt\"\n"
        try Data(script.utf8).write(to: binary)
        let copy = try makeClone(of: source)
        XCTAssertNil(try metadata(copy)["CFBundleURLTypes"])
        try open(copy)
        let profile = try XCTUnwrap(library.first).browserData.path
        let args = try String(contentsOf: output.appending(path: "args.txt"), encoding: .utf8)
        XCTAssertTrue(args.contains("--user-data-dir=" + profile))
        XCTAssertTrue(args.contains("--multi-instance"))
        XCTAssertEqual(try String(contentsOf: output.appending(path: "discord.txt"), encoding: .utf8), profile + "\n")
    }

    func testTransferSkipsDownloadedCodeOnlyInDiscordProfiles() throws {
        let source = tmp.appending(path: "source")
        let data = source.appending(path: "data/discord")
        try TestBundles.directory(data)
        let kept = ["Cookies", "settings.json", "Local Storage", "Preferences"]
        let skipped = ["app-0.0.429", "phoenix-2.0", "installer.db", "download-app", "install-state", "Cache"]
        for name in kept + skipped { try Data().write(to: data.appending(path: name)) }
        for id in [DiscordLauncher.bundleID, "another.app"] {
            let target = tmp.appending(path: id)
            try CloneTransfer.copyData(from: source, to: target, sourceID: id)
            let result = try files.contentsOfDirectory(atPath: target.appending(path: "data/discord").path)
            XCTAssertEqual(Set(result), Set(id == DiscordLauncher.bundleID ? kept : kept + skipped))
        }
    }
}
