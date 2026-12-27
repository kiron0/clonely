import XCTest
@testable import ClonelyKit

final class FirstClonePromptTests: XCTestCase {
    private func copy(sourceID: String = "test.app", mentionsMenuBar: Bool = true) -> (title: String, message: String) {
        FirstClonePrompt.dialogCopy(cloneName: "Reader Work", sourceTitle: "Reader", sourceID: sourceID,
                                    mentionsMenuBar: mentionsMenuBar)
    }

    func testNamesTheCloneAndReassuresAboutTheOriginal() {
        XCTAssertEqual(copy().title, "Reader Work is ready")
        XCTAssertTrue(copy().message.contains("sign in with your other account"))
        XCTAssertTrue(copy().message.contains("Reader keeps the account it has now"))
    }

    func testMentionsTheMenuBarOnlyWhenItsItemIsShown() {
        XCTAssertTrue(copy().message.contains("menu bar"))
        XCTAssertFalse(copy(mentionsMenuBar: false).message.contains("menu bar"))
    }

    func testPasswordAdviceIsOnlyForAppsThatAskForIt() {
        XCTAssertTrue(copy(sourceID: "com.anthropic.claudefordesktop").message.contains("Always Allow"))
        XCTAssertFalse(copy().message.contains("password"))
    }
}
