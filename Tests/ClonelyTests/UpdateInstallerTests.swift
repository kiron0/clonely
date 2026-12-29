import CryptoKit
import XCTest
@testable import ClonelyKit

private final class ReleaseServer: URLProtocol {
    struct Reply {
        var status = 200
        var body = Data()
        var address: URL?
    }

    static var replies: [String: Reply] = [:]
    static var requested: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.requested.append(url.absoluteString)
        let reply = Self.replies[url.absoluteString] ?? Reply(status: 404)
        guard let response = HTTPURLResponse(url: reply.address ?? url, statusCode: reply.status, httpVersion: nil,
                                             headerFields: ["Content-Length": String(reply.body.count)]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class UpdateInstallerTests: XCTestCase {
    private let release = PublishedRelease(tag: "2.0", page: URL(string: "https://github.com/kiron0/clonely/releases/tag/v2.0")!)
    private let archive = "https://github.com/kiron0/clonely/releases/download/v2.0/Clonely-v2.0.zip"
    private let files = FileManager.default
    private var folder: URL!
    private var installed: URL!

    override func setUp() async throws {
        let workspace = try TestBundles.temporaryWorkspace(name)
        folder = workspace
        addTeardownBlock { TestBundles.discard(workspace) }
        installed = try app("1.0", in: "Installed")
        ReleaseServer.replies = [:]
        ReleaseServer.requested = []
    }

    private func app(_ version: String, identifier: String = "test.clonely.update", minimumSystem: String = "13.0", in place: String) throws -> URL {
        let root = folder.appending(path: place)
        let bundle = try TestBundles.createSampleBundle(named: "Clonely", applicationID: identifier, electron: false, in: root)
        var info = try XCTUnwrap(ClonePlist.bundleMetadata(of: bundle))
        info["CFBundleShortVersionString"] = version
        info["LSMinimumSystemVersion"] = minimumSystem
        try TestBundles.save(info, in: bundle.appending(path: "Contents"))
        let signing = try SystemTool("/usr/bin/codesign", arguments: [
            "--force", "--sign", "-", "--identifier", identifier, "--requirements", "=designated => identifier \"\(identifier)\"", bundle.path,
        ])
        XCTAssertEqual(signing.status, 0, signing.diagnostic)
        return bundle
    }

    private func publish(_ bundle: URL, checksum: String? = nil) throws {
        let file = folder.appending(path: UUID().uuidString + ".zip")
        XCTAssertEqual(try SystemTool("/usr/bin/ditto", arguments: ["-c", "-k", "--sequesterRsrc", "--keepParent", bundle.path, file.path]).status, 0)
        let bytes = try Data(contentsOf: file)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        ReleaseServer.replies[archive] = .init(body: bytes, address: URL(string: "https://release-assets.githubusercontent.com/clonely"))
        ReleaseServer.replies[archive + ".sha256"] = .init(body: Data("\(checksum ?? digest)  Clonely-v2.0.zip\n".utf8))
    }

    private func session() -> UpdateSession {
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [ReleaseServer.self]
        return UpdateSession(installer: UpdateInstaller(replacing: installed, client: URLSession(configuration: settings),
                                                        workspaces: folder.appending(path: "Updates")))
    }

    private func settle(_ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(20)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func prepared() async -> UpdateSession {
        let session = session()
        session.start(release)
        await settle { !session.isLoading }
        return session
    }

    private func endedProcess() throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        return process.processIdentifier
    }

    private var installedVersion: String? { ClonePlist.bundleMetadata(of: installed)?["CFBundleShortVersionString"] as? String }
    private var leftovers: [String] { (try? files.contentsOfDirectory(atPath: folder.appending(path: "Updates").path)) ?? [] }

    func testADownloadedUpdateWaitsUntilTheUserRestarts() async throws {
        try publish(try app("2.0", in: "New"))
        let session = await prepared()
        XCTAssertEqual(session.phase, .ready)
        XCTAssertTrue(session.isReady(for: release))
        session.leave()
        XCTAssertEqual(session.phase, .ready)
        XCTAssertEqual(installedVersion, "1.0")
        let requests = ReleaseServer.requested.count
        session.start(release)
        XCTAssertEqual(ReleaseServer.requested.count, requests)
        XCTAssertFalse(ReleaseServer.requested.contains { $0.contains("api.github.com") })
        session.cancel()
        XCTAssertEqual(leftovers, [])
    }

    func testTheDownloadIsCountedInBytes() async throws {
        try publish(try app("2.0", in: "New"))
        let size = Int64(try XCTUnwrap(ReleaseServer.replies[archive]).body.count)
        let session = session()
        var shown: [DownloadProgress] = []
        let watch = session.$phase.sink { if case .downloading(let progress) = $0 { shown.append(progress) } }
        session.start(release)
        await settle { !session.isLoading }
        watch.cancel()
        XCTAssertGreaterThan(size, 100)
        XCTAssertEqual(shown.last?.total, size)
        XCTAssertLessThanOrEqual(try XCTUnwrap(shown.last).received, size)
        XCTAssertGreaterThan(try XCTUnwrap(shown.last).received, 100)
    }

    func testTheSwapReplacesTheAppAndOpensIt() async throws {
        let update = try app("2.0", in: "Staging/Workspace/Unpacked")
        XCTAssertEqual(setxattr(installed.path, "com.apple.quarantine", "0081;0;Safari;", 15, 0, 0), 0)
        try UpdateInstaller(replacing: installed).handOver(update, afterExitOf: try endedProcess())
        let opened = installed.deletingLastPathComponent().appending(path: "args.txt")
        await settle { files.fileExists(atPath: opened.path) }
        XCTAssertTrue(files.fileExists(atPath: opened.path))
        XCTAssertEqual(installedVersion, "2.0")
        XCTAssertTrue(LocalSignature.isIntact(installed, includingNestedCode: true))
        XCTAssertEqual(getxattr(installed.path, "com.apple.quarantine", nil, 0, 0, 0), -1)
        XCTAssertFalse(files.fileExists(atPath: folder.appending(path: "Staging/Workspace").path))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: installed.deletingLastPathComponent().path).filter { $0.contains("Clonely") }, ["Clonely.app"])
    }

    func testASwapThatFailsItsCheckOpensTheOldApp() async throws {
        let update = try app("2.0", identifier: "test.clonely.other", in: "Staging/Workspace/Unpacked")
        try UpdateInstaller(replacing: installed).handOver(update, afterExitOf: try endedProcess())
        let opened = installed.deletingLastPathComponent().appending(path: "args.txt")
        await settle { files.fileExists(atPath: opened.path) }
        XCTAssertTrue(files.fileExists(atPath: opened.path))
        XCTAssertEqual(installedVersion, "1.0")
    }

    func testAStagedAppIsCheckedAgainBeforeTheRestart() async throws {
        try publish(try app("2.0", in: "New"))
        let session = await prepared()
        let staged = try XCTUnwrap(files.enumerator(at: folder.appending(path: "Updates"), includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.first { $0.lastPathComponent == "Info.plist" })
        try Data("changed".utf8).write(to: staged)
        session.install(whenIdle: {}, quit: { XCTFail("A changed update quit Clonely") })
        await settle { session.phase != .restarting }
        XCTAssertEqual(session.phase, .failed(.untrustedApp))
        XCTAssertEqual(leftovers, [])
    }

    func testUntrustedDownloadsAreRefused() async throws {
        let genuine = try app("2.0", in: "New")
        try publish(genuine, checksum: String(repeating: "0", count: 64))
        var phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.checksumMismatch))

        for candidate in [try app("2.0", identifier: "test.clonely.other", in: "Other"), try app("1.9", in: "Older")] {
            try publish(candidate)
            phase = await prepared().phase
            XCTAssertEqual(phase, .failed(.untrustedApp))
        }

        try Data("changed".utf8).write(to: genuine.appending(path: "Contents/MacOS/Clonely"))
        try publish(genuine)
        phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.untrustedApp))
        XCTAssertEqual(leftovers, [])
    }

    func testDownloadProblemsAreToldApart() async throws {
        var phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.downloadFailed))
        ReleaseServer.replies[archive + ".sha256"] = .init(status: 429)
        phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.requestThrottled))
        try publish(try app("2.0", in: "New"))
        ReleaseServer.replies[archive]?.address = URL(string: "https://githubusercontent.com.example.org/clonely")
        phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.downloadFailed))
    }

    func testANewerSystemRequirementStopsTheUpdate() async throws {
        try publish(try app("2.0", minimumSystem: "99.0", in: "New"))
        let phase = await prepared().phase
        XCTAssertEqual(phase, .failed(.needsNewerSystem("99.0")))
    }

    func testClosingTheDialogStopsOnlyADownloadTheUserStarted() async throws {
        try publish(try app("2.0", in: "New"))
        let background = session()
        background.start(release, inBackground: true)
        background.leave()
        XCTAssertTrue(background.isLoading)
        await settle { !background.isLoading }
        XCTAssertEqual(background.phase, .ready)
        background.cancel()

        let asked = session()
        asked.start(release)
        asked.leave()
        XCTAssertEqual(asked.phase, .idle)
        asked.start(release)
        await settle { !asked.isLoading }
        XCTAssertEqual(asked.phase, .ready)
    }

    func testNotesCoverEveryVersionInBetween() async throws {
        let notes = ["2.1", "2.0", "1.5", "1.0"].map { "## \($0)\n\n- **Change**: In \($0).\n" }.joined(separator: "\n")
        ReleaseServer.replies["https://github.com/kiron0/clonely/releases/download/v2.0/CHANGELOG.md"] = .init(body: Data(notes.utf8))
        let session = session()
        await session.loadNotes(for: release, newerThan: "1.0")
        XCTAssertEqual(session.notes.map(\.version), ["2.0", "1.5"])
    }

    func testAnUpdateGoesToApplicationsWhenClonelyRunsFromAReadOnlyCopy() throws {
        let shared = URL(fileURLWithPath: "/Applications/Clonely.app")
        XCTAssertEqual(UpdateHandover.destination(for: installed), installed)
        XCTAssertEqual(UpdateHandover.destination(for: URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/y/d/Clonely.app")), shared)
        let image = folder.appending(path: "Clonely.dmg").path
        let mount = folder.appending(path: "Mounted")
        XCTAssertEqual(try SystemTool("/usr/bin/hdiutil", arguments: ["create", "-quiet", "-srcfolder", installed.deletingLastPathComponent().path, image]).status, 0)
        XCTAssertEqual(try SystemTool("/usr/bin/hdiutil", arguments: ["attach", image, "-quiet", "-nobrowse", "-readonly", "-mountpoint", mount.path]).status, 0)
        defer { _ = try? SystemTool("/usr/bin/hdiutil", arguments: ["detach", mount.path, "-quiet", "-force"]) }
        XCTAssertTrue(files.fileExists(atPath: mount.appending(path: "Clonely.app").path))
        XCTAssertEqual(UpdateHandover.destination(for: mount.appending(path: "Clonely.app")), shared)
    }

    func testTheAdministratorScriptIsValid() throws {
        let place = URL(fileURLWithPath: "/tmp/It's \"here\" \\ now/Clonely.app")
        let handover = UpdateHandover(staged: place, destination: place, current: place, requirement: "identifier \"test.clonely\"")
        let compiled = try SystemTool("/usr/bin/osacompile", arguments: ["-o", folder.appending(path: "admin.scpt").path, "-e", handover.administratorScript])
        XCTAssertEqual(compiled.status, 0, compiled.diagnostic)
    }

    func testOnlyAFullChecksumIsAccepted() {
        let digest = String(repeating: "aB", count: 32)
        XCTAssertEqual(UpdateInstaller.readChecksum("\(digest)  Clonely-v2.0.zip\n"), digest.lowercased())
        for text in ["", "Not Found", String(digest.dropLast()), digest + "0", String(repeating: "g", count: 64)] {
            XCTAssertNil(UpdateInstaller.readChecksum(text), text)
        }
    }
}
