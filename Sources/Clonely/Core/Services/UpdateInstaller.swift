import CryptoKit
import Foundation
import Security

public enum UpdateProblem: Error, Equatable, Sendable {
    case downloadFailed
    case requestThrottled
    case checksumMismatch
    case untrustedApp
    case needsNewerSystem(String)
    case unpackingFailed
    case installerFailed
}

extension PublishedRelease {
    var archive: URL {
        let tag = url.lastPathComponent
        return url.deletingLastPathComponent().deletingLastPathComponent().appending(path: "download/\(tag)/Clonely-\(tag).zip")
    }

    var checksum: URL { archive.appendingPathExtension("sha256") }
    var changelog: URL { archive.deletingLastPathComponent().appending(path: "CHANGELOG.md") }
}

public struct DownloadProgress: Equatable, Sendable {
    public var received: Int64 = 0
    public var total: Int64 = 0
    public var bytesPerSecond: Int64 = 0

    public init(received: Int64 = 0, total: Int64 = 0, bytesPerSecond: Int64 = 0) {
        (self.received, self.total, self.bytesPerSecond) = (received, total, bytesPerSecond)
    }

    public var fraction: Double { total > 0 ? min(1, max(0, Double(received) / Double(total))) : 0 }
}

public struct UpdateInstaller: Sendable {
    let installed: URL
    let client: URLSession
    let workspaces: URL

    public init(replacing installed: URL, client: URLSession = .init(configuration: .ephemeral), workspaces: URL? = nil) {
        self.installed = installed
        self.client = client
        self.workspaces = workspaces ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "\(Bundle.main.bundleIdentifier ?? "Clonely")/Updates")
    }

    public func removeAbandonedWork() { try? FileManager.default.removeItem(at: workspaces) }

    func makeWorkspace() throws -> URL {
        let folder = workspaces.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func fetchNotes(of release: PublishedRelease) async throws -> [ChangelogEntry] {
        let (bytes, reply) = try await client.data(for: Self.request(for: release.changelog))
        try Self.validate(reply)
        return Changelog.readEntries(String(decoding: bytes, as: UTF8.self))
    }

    func download(_ release: PublishedRelease, to workspace: URL, report: @escaping @Sendable (Int64, Int64) -> Void) async throws -> URL {
        let expected = try await fetchChecksum(of: release)
        let observer = DownloadObserver(report: report)
        let (file, reply) = try await client.download(for: Self.request(for: release.archive), delegate: observer)
        defer { try? FileManager.default.removeItem(at: file) }
        try Self.validate(reply)
        guard try Self.digest(of: file) == expected else { throw UpdateProblem.checksumMismatch }
        let archive = workspace.appending(path: "Clonely.zip")
        try FileManager.default.moveItem(at: file, to: archive)
        return archive
    }

    func unpack(_ archive: URL, of release: PublishedRelease, in workspace: URL) async throws -> URL {
        let folder = workspace.appending(path: "Unpacked")
        let unpacking = try SystemTool("/usr/bin/ditto", arguments: ["-x", "-k", archive.path, folder.path])
        guard unpacking.status == 0 else { throw UpdateProblem.unpackingFailed }
        try? FileManager.default.removeItem(at: archive)
        let app = folder.appending(path: "Clonely.app")
        try inspect(app, version: release.version)
        return app
    }

    func inspect(_ app: URL, version: String, system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) throws {
        guard (try? app.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
              let info = ClonePlist.bundleMetadata(of: app), let current = ClonePlist.bundleMetadata(of: installed),
              let identifier = info["CFBundleIdentifier"] as? String, identifier == current["CFBundleIdentifier"] as? String,
              info["CFBundleShortVersionString"] as? String == version,
              Self.satisfiesRequirement(of: installed, app) else { throw UpdateProblem.untrustedApp }
        let running = [system.majorVersion, system.minorVersion, system.patchVersion]
        if let minimum = info["LSMinimumSystemVersion"] as? String, let needed = NumericParts.splitDigits(minimum),
           NumericParts.compare(needed, running) == .orderedDescending { throw UpdateProblem.needsNewerSystem(minimum) }
    }

    func inspectAgain(_ app: URL, version: String) async throws { try inspect(app, version: version) }

    func handOver(_ app: URL, afterExitOf process: Int32 = ProcessInfo.processInfo.processIdentifier) throws {
        guard let requirement = requirementText() else { throw UpdateProblem.untrustedApp }
        try UpdateHandover(staged: app, destination: UpdateHandover.destination(for: installed), current: installed,
                           requirement: requirement).start(afterExitOf: process)
    }

    static func readChecksum(_ text: String) -> String? {
        guard let value = text.split(whereSeparator: \.isWhitespace).first?.lowercased(), value.utf8.count == 64,
              value.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return value
    }

    private func fetchChecksum(of release: PublishedRelease) async throws -> String {
        let (bytes, reply) = try await client.data(for: Self.request(for: release.checksum))
        try Self.validate(reply)
        guard let value = Self.readChecksum(String(decoding: bytes, as: UTF8.self)) else { throw UpdateProblem.checksumMismatch }
        return value
    }

    private static func request(for location: URL) -> URLRequest {
        var query = URLRequest(url: location, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        query.setValue("Clonely", forHTTPHeaderField: "User-Agent")
        query.httpShouldHandleCookies = false
        return query
    }

    private static func validate(_ reply: URLResponse) throws {
        let http = reply as? HTTPURLResponse
        if http?.statusCode == 429 { throw UpdateProblem.requestThrottled }
        guard http?.statusCode == 200, let address = http?.url, address.scheme == "https", let host = address.host,
              host == "github.com" || host.hasSuffix(".githubusercontent.com") else { throw UpdateProblem.downloadFailed }
    }

    private static func digest(of file: URL) throws -> String {
        let bytes = try Data(contentsOf: file, options: .mappedIfSafe)
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private static func requirement(of app: URL) -> SecRequirement? {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess else { return nil }
        return requirement
    }

    func requirementText() -> String? {
        var text: CFString?
        guard let requirement = Self.requirement(of: installed),
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess else { return nil }
        return text as String?
    }

    private static func satisfiesRequirement(of installed: URL, _ candidate: URL) -> Bool {
        var update: SecStaticCode?
        guard let requirement = requirement(of: installed),
              SecStaticCodeCreateWithPath(candidate as CFURL, [], &update) == errSecSuccess, let update else { return false }
        let policy = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
        return SecStaticCodeCheckValidity(update, policy, requirement) == errSecSuccess
    }
}

private final class DownloadObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let report: @Sendable (Int64, Int64) -> Void
    private var observation: NSKeyValueObservation?

    init(report: @escaping @Sendable (Int64, Int64) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [report, weak task] _, _ in
            if let task { report(task.countOfBytesReceived, task.countOfBytesExpectedToReceive) }
        }
    }
}
