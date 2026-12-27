import XCTest
@testable import ClonelyKit

final class CloneNameTests: XCTestCase {
    func testOrdinaryNamesPass() {
        for name in ["Claude Work", "Caf\u{e9} 2", "a.b", "\u{1F600} Chat", " padded "] {
            XCTAssertNil(CloneName.problem(with: name), name)
        }
    }

    func testNamesThatWouldEscapeOrHideTheAppAreRefused() {
        for name in ["", "   ", "../../evil", "a/b", "a:b", ".hidden", "a\nb", String(repeating: "x", count: 201)] {
            XCTAssertNotNil(CloneName.problem(with: name), name)
        }
    }
}
