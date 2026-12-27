import Foundation

public struct PublishedRelease: Sendable, Equatable {
    public let version: String
    public let url: URL

    public init(tag: String, page: URL) {
        (version, url) = (tag, page)
    }
}

public enum ReleaseLookupError: Equatable, Error {
    case invalidPublication(String)
    case requestThrottled
}

public protocol ReleaseProvider: Sendable {
    func fetchPublication() async throws -> PublishedRelease
}

public enum ReleaseTag {
    static func tag(_ value: String) -> String {
        let label = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.first?.lowercased() == "v" ? String(label.dropFirst()) : label
    }

    static func versionParts(_ label: String) -> [Int]? {
        NumericParts.splitDigits(tag(label))
    }

    public static func supersedes(_ remote: String, installed local: String) -> Bool {
        guard let update = versionParts(remote), let baseline = versionParts(local) else { return false }
        return NumericParts.compare(update, baseline) == .orderedDescending
    }
}

public struct GitHubReleases: ReleaseProvider {
    private let client: URLSession
    private let endpoint: URLRequest

    public init(endpoint location: URL, client: URLSession = .init(configuration: .ephemeral)) {
        var query = URLRequest(url: location, timeoutInterval: 15)
        query.allHTTPHeaderFields = ["User-Agent": "Clonely", "Accept": "application/vnd.github+json"]
        query.httpShouldHandleCookies = false
        self.endpoint = query
        self.client = client
    }

    private struct Publication: Decodable {
        let tagName: String
        let htmlUrl: URL
        let draft, prerelease: Bool?
    }

    static func decodeResponse(_ payload: Data) throws -> PublishedRelease {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let item = try? decoder.decode(Publication.self, from: payload),
              item.draft != true, item.prerelease != true else {
            throw ReleaseLookupError.invalidPublication("Expected a published release")
        }
        let link = item.htmlUrl
        guard link.scheme == "https", link.host == "github.com", link.user == nil else {
            throw ReleaseLookupError.invalidPublication("Expected a GitHub release page")
        }
        return .init(tag: ReleaseTag.tag(item.tagName), page: link)
    }

    static func publication(from bytes: Data, response: URLResponse) throws -> PublishedRelease {
        let http = response as? HTTPURLResponse
        if http?.statusCode == 429 || (http?.statusCode == 403 && http?.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0") {
            throw ReleaseLookupError.requestThrottled
        }
        guard http?.statusCode == 200 else {
            throw ReleaseLookupError.invalidPublication("Release request failed")
        }
        return try decodeResponse(bytes)
    }

    public func fetchPublication() async throws -> PublishedRelease {
        let (bytes, reply) = try await client.data(for: endpoint)
        return try Self.publication(from: bytes, response: reply)
    }
}
