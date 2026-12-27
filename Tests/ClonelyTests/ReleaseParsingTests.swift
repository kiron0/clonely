import XCTest
@testable import ClonelyKit

final class ReleaseParsingTests: XCTestCase {
    private func reply(_ page: String, _ code: Int = 200) throws -> HTTPURLResponse {
        try XCTUnwrap(HTTPURLResponse(url: try XCTUnwrap(URL(string: page)), statusCode: code, httpVersion: nil, headerFields: nil))
    }

    func testUpdateLimitIsDistinctFromOtherFailures() throws {
        let page = "https://github.com/kiron0/clonely/releases/tag/v3.1"
        for (code, limited) in [(429, true), (403, false), (404, false), (500, false)] {
            XCTAssertThrowsError(try GitHubReleases.publication(at: try reply(page, code))) { error in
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

    func testTheVersionComesFromTheAddressOfTheLatestRelease() throws {
        let page = "https://github.com/kiron0/clonely/releases/tag/v3.1"
        let published = try GitHubReleases.publication(at: try reply(page))
        XCTAssertEqual(published.version, "3.1")
        XCTAssertEqual(published.url.absoluteString, page)
        for unusable in ["https://github.com/kiron0/clonely/releases", "https://github.com/kiron0/clonely/releases/latest",
                         "https://github.com/kiron0/clonely/releases/tag/nightly", "http://github.com/kiron0/clonely/releases/tag/v3.1",
                         "https://github.com.example.org/kiron0/clonely/releases/tag/v3.1", "https://x@github.com/kiron0/clonely/releases/tag/v3.1",
                         "https://github.com/login?return_to=/kiron0/clonely/releases/tag/v3.1"] {
            XCTAssertThrowsError(try GitHubReleases.publication(at: try reply(unusable)), unusable)
        }
    }

    func testTheLookupAvoidsTheLimitedService() {
        let request = GitHubReleases.request(for: URL(string: "https://github.com/kiron0/clonely/releases/latest")!)
        XCTAssertEqual(request.httpMethod, "HEAD")
        XCTAssertEqual(request.timeoutInterval, 15)
        XCTAssertFalse(request.httpShouldHandleCookies)
    }
}
