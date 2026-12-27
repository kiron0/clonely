import XCTest
@testable import ClonelyKit

final class WorkspaceLookupTests: XCTestCase {
    func testBrowserAndUnregisteredSchemes() throws {
        let browser = try XCTUnwrap(SchemeRegistry.registeredApp(forScheme: "https"))
        XCTAssertEqual(browser.pathExtension, "app")
        for invalid in ["", "9invalid", "http://", "unregistered-" + UUID().uuidString] {
            XCTAssertNil(SchemeRegistry.registeredApp(forScheme: invalid))
        }
    }
}
