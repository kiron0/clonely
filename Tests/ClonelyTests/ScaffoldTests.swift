import XCTest
@testable import ClonelyKit

final class ScaffoldTests: XCTestCase {
    func testPlistKeys() {
        XCTAssertEqual(ClonelyPlistKey.sourceID, "ClonelyTargetBundleID")
        XCTAssertEqual(ClonelyPlistKey.cloneNamespace, "io.coreify.clonely.")
    }
}
