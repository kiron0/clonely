import XCTest
@testable import ClonelyKit

final class LauncherIntegrationTests: BundleTestCase {
    private var home: URL { tmp.appending(path: "home") }
    private var lock: URL { LinkOwnership.leaseFile(userHome: home.path) }
    private var support: URL { home.appending(path: "Library/Application Support/Clonely/studio") }

    private func worker(timeout: TimeInterval) -> pid_t? {
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        repeat {
            if let record = try? String(contentsOf: lock, encoding: .utf8),
               let first = record.components(separatedBy: " ").first, let id = pid_t(first), id > 1 { return id }
            Thread.sleep(forTimeInterval: 0.04)
        } while ContinuousClock.now < deadline
        return nil
    }

    private func makePair(codex: Bool = false) throws -> (URL, URL) {
        let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        let launcher = products.appending(path: ClonePlist.bootstrapName)
        XCTAssertTrue(files.isExecutableFile(atPath: launcher.path))
        let source = try TestBundles.createSampleBundle(named: "Lantern", applicationID: "test.clonely." + UUID().uuidString,
                                                    electron: !codex, brandedFramework: codex, in: tmp)
        let plan = CloneSpec(name: "Studio", profileKey: "studio", originalApp: try SourceInspection.readSource(source))
        let copy = try CloneBuilder(launcherTool: launcher).installCopy(plan, artwork: .marked(.systemPurple), in: output)
        try TestBundles.directory(home)
        addTeardownBlock { [self] in
            if let id = worker(timeout: 2) { kill(id, SIGTERM) }
        }
        return (source, copy)
    }

    @discardableResult
    private func executeSample(_ copy: URL) throws -> String {
        let task = Process()
        task.executableURL = copy.appending(path: "Contents/MacOS/clonely-launcher")
        var settings = ProcessInfo.processInfo.environment
        settings["CODEX_HOME"] = nil
        settings["HOME"] = home.path
        task.environment = settings
        try task.run()
        task.waitUntilExit()
        XCTAssertEqual(task.terminationStatus, 0)
        return try String(contentsOf: output.appending(path: "args.txt"), encoding: .utf8)
    }

    func testWorkerIsReparentedAndReused() throws {
        let (_, app) = try makePair()
        try executeSample(app)
        let id = try XCTUnwrap(worker(timeout: 5))
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, id]
        var process = kinfo_proc()
        var length = MemoryLayout.size(ofValue: process)
        XCTAssertEqual(sysctl(&query, 4, &process, &length, nil, 0), 0)
        XCTAssertEqual(process.kp_eproc.e_ppid, 1)
        try executeSample(app)
        Thread.sleep(forTimeInterval: 0.75)
        XCTAssertEqual(worker(timeout: 0), id)
        XCTAssertEqual(kill(id, 0), 0)
    }

    func testOwnProgramAndProfileWithoutCodex() throws {
        let (_, app) = try makePair()
        let profile = support.appending(path: "data")
        let args = try executeSample(app)
        XCTAssertTrue(args.hasPrefix(app.path + "/Contents/MacOS/Lantern "))
        XCTAssertTrue(args.contains("--user-data-dir=" + profile.path))
        XCTAssertTrue(args.contains("--use-mock-keychain"))
        XCTAssertTrue(files.fileExists(atPath: profile.path))
        XCTAssertEqual(try String(contentsOf: output.appending(path: "env.txt"), encoding: .utf8), "CODEX_HOME=\n")
    }

    func testCommandLineToolsGetTheirOwnFolder() throws {
        let (_, app) = try makePair(codex: true)
        try executeSample(app)
        let cli = support.appending(path: "codex-home")
        XCTAssertTrue(files.fileExists(atPath: cli.path))
        XCTAssertEqual(try String(contentsOf: output.appending(path: "env.txt"), encoding: .utf8), "CODEX_HOME=\(cli.path)\n")
    }

    func testSourceUpgradeRebuildsAndReleasesStagingDirectory() throws {
        let (source, app) = try makePair()
        let key = ClonelyPlistKey.copiedRelease
        XCTAssertEqual(try metadata(app)[key] as? String, "1.0 (100)")
        try TestBundles.changeSampleRelease(of: source, short: "3.6", build: "407")
        XCTAssertTrue(try executeSample(app).contains("--user-data-dir="))
        let updated = try metadata(app)
        XCTAssertEqual(updated[key] as? String, "3.6 (407)")
        XCTAssertEqual(updated["CFBundleShortVersionString"] as? String, "3.6")
        XCTAssertTrue(files.fileExists(atPath: support.appending(path: "resync.lock").path))
        XCTAssertFalse(try files.contentsOfDirectory(atPath: output.path).contains { $0.hasPrefix(CloneStore.stagingPrefix) })
    }

    func testUnavailableFrameworkPreservesLastGoodBuild() throws {
        let (source, app) = try makePair()
        try TestBundles.changeSampleRelease(of: source, short: "3", build: "200")
        try files.removeItem(at: source.appending(path: "Contents/Frameworks/Electron Framework.framework"))
        XCTAssertTrue(try executeSample(app).contains("--use-mock-keychain"))
        XCTAssertEqual(LaunchManifest.read(at: app)?.copiedRelease, "1.0 (100)")
    }

    func testMissingProgramIsRepairedBeforeExecution() throws {
        let (_, app) = try makePair()
        let binary = app.appending(path: "Contents/MacOS/Lantern")
        try files.removeItem(at: binary)
        XCTAssertTrue(try executeSample(app).hasPrefix(binary.path))
        XCTAssertTrue(files.isExecutableFile(atPath: binary.path))
    }
}
