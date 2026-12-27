import XCTest
@testable import ClonelyKit

final class LibrarySearchTests: XCTestCase {
    func testSearchIncludesTitleAndSourceButNotDirectory() {
        for term in ["", "   ", "emiLE", " desk ", "MAIL", "Applications", "random"] {
            let match = CloneFilter.includesQuery(name: "Émile Desk", sourcePath: "/Applications/Mail.app", query: term)
            XCTAssertEqual(match, !["Applications", "random"].contains(term), term)
        }
    }
}
