import XCTest
@testable import ClonelyKit

final class ReleaseParsingTests: XCTestCase {
    func testUpdateLimitIsDistinctFromOtherFailures() throws {
        let endpoint = try XCTUnwrap(URL(string: "https://api.github.com/repos/kiron0/clonely/releases/latest"))
        for (code, remaining, limited) in [(429, "1", true), (403, "0", true), (403, "2", false), (500, "0", false)] {
            let reply = try XCTUnwrap(HTTPURLResponse(url: endpoint, statusCode: code, httpVersion: nil,
                                                     headerFields: ["x-ratelimit-remaining": remaining]))
            XCTAssertThrowsError(try GitHubReleases.publication(from: Data(), response: reply)) { error in
                XCTAssertEqual((error as? ReleaseLookupError) == .requestThrottled, limited)
            }
        }
    }

    func testVersionTagsUseNumericPrecedence() {
        for (low, high) in [("1.4.5", "1.4.6"), ("1.4.9", "1.5"), ("1.9", "2.0"), ("1.9", "v1.10"), ("2.3", "2.3.1")] {
            XCTAssertTrue(ReleaseTag.supersedes(high, installed: low))
            XCTAssertFalse(ReleaseTag.supersedes(low, installed: high))
        }
        for other in ["", "unreleased", "3.0", "v3.0.0", "V3", "3..1", "v3.0-beta"] {
            XCTAssertFalse(ReleaseTag.supersedes(other, installed: "3.0"))
            XCTAssertFalse(ReleaseTag.supersedes("3.0", installed: other))
        }
    }

    func testOnlyPublishedReleasesWithGitHubLinksAreAccepted() throws {
        let page = "https://github.com/kiron0/clonely/releases/tag/v3.1"
        func decode(_ variant: [String: Any]) throws -> PublishedRelease {
            let fields: [String: Any] = ["html_url": page, "tag_name": "v3.1"]
            let input = try JSONSerialization.data(withJSONObject: fields.merging(variant) { _, new in new })
            return try GitHubReleases.decodeResponse(input)
        }
        let published = try decode(["draft": false, "prerelease": false])
        XCTAssertEqual(published.version, "3.1")
        XCTAssertEqual(published.url.absoluteString, page)
        for flag in ["draft", "prerelease"] { XCTAssertThrowsError(try decode([flag: true])) }
        for unsafe in ["file:///tmp/example", "http://github.com/a", "https://github.com.example.org", "https://x@github.com"] {
            XCTAssertThrowsError(try decode(["html_url": unsafe]))
        }
        XCTAssertThrowsError(try GitHubReleases.decodeResponse(Data([255])))
    }
}
