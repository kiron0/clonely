import XCTest
@testable import ClonelyKit

final class PasswordRuleTests: XCTestCase {
    func testAcceptsOnlyPasswordsThatMeetEveryRule() {
        for password in ["abcdefg1", "correct-horse", "p\u{E4}ssword!", "\u{995}\u{996}\u{997}\u{998}\u{999}\u{99A}\u{99B}1"] {
            XCTAssertTrue(PasswordRule.accepts(password), password)
        }
        for password in ["", "abc1", "abcdefgh", "12345678", "        ", "abc defgh"] {
            XCTAssertFalse(PasswordRule.accepts(password), password)
        }
    }

    func testEachRuleIsCheckedAlone() {
        XCTAssertTrue(PasswordRule.length.isMet(by: "12345678"))
        XCTAssertFalse(PasswordRule.length.isMet(by: "1234567"))
        XCTAssertTrue(PasswordRule.letter.isMet(by: "1a"))
        XCTAssertFalse(PasswordRule.letter.isMet(by: "1!"))
        XCTAssertTrue(PasswordRule.numberOrSymbol.isMet(by: "a!"))
        XCTAssertFalse(PasswordRule.numberOrSymbol.isMet(by: "a b"))
    }
}
