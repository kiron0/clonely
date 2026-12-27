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
        self.endpoint = Self.request(for: location)
        self.client = client
    }

    static func request(for location: URL) -> URLRequest {
        var query = URLRequest(url: location, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        query.httpMethod = "HEAD"
        query.setValue("Clonely", forHTTPHeaderField: "User-Agent")
        query.httpShouldHandleCookies = false
        return query
    }

    static func publication(at response: URLResponse) throws -> PublishedRelease {
        let http = response as? HTTPURLResponse
        if http?.statusCode == 429 { throw ReleaseLookupError.requestThrottled }
        guard http?.statusCode == 200, let page = http?.url else {
            throw ReleaseLookupError.invalidPublication("Release request failed")
        }
        let path = page.pathComponents
        guard page.scheme == "https", page.host == "github.com", page.user == nil,
              path.count == 6, path[3] == "releases", path[4] == "tag", ReleaseTag.versionParts(path[5]) != nil else {
            throw ReleaseLookupError.invalidPublication("Expected a GitHub release page")
        }
        return .init(tag: ReleaseTag.tag(path[5]), page: page)
    }

    public func fetchPublication() async throws -> PublishedRelease {
        let (_, reply) = try await client.data(for: endpoint)
        return try Self.publication(at: reply)
    }
}
