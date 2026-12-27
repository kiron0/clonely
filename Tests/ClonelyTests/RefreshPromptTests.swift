import XCTest
@testable import ClonelyKit

final class RefreshPromptTests: XCTestCase {
    func testOnlyAnUpgradeCanTriggerDailyReminders() {
        let start = Date(timeIntervalSince1970: 1000)
        let pairs: [(String?, String?, Bool)] = [
            ("1.9", "1.10", true), ("5.3 (5.3)", "18.1 (18.1)", true), ("5", "5", false),
            ("18.1", "5.3", false), ("1", nil, false), (nil, "2", false)
        ]
        for (old, new, eligible) in pairs {
            for elapsed in [0, 86399, 86400, 86401] {
                let due = RefreshPrompt.shouldOfferRefresh(savedRelease: old, installed: new, lastShown: start, now: start.addingTimeInterval(Double(elapsed)))
                XCTAssertEqual(due, eligible && elapsed >= 86400)
            }
            XCTAssertEqual(RefreshPrompt.shouldOfferRefresh(savedRelease: old, installed: new, lastShown: nil, now: start), eligible)
        }
    }

    func testVersionFormattingAndPasswordAdvice() {
        for unchanged in ["3 (20)", "(20)", "3.2"] {
            XCTAssertEqual(RefreshPrompt.conciseLabel(unchanged), unchanged)
        }
        XCTAssertEqual(RefreshPrompt.conciseLabel("3.1 (3.1)"), "3.1")
        for id in ["com.anthropic.claudefordesktop", "test.app"] {
            let copy = RefreshPrompt.dialogCopy(cloneName: "Studio", sourceTitle: "Reader", sourceID: id,
                                           savedRelease: "3.1 (3.1)", installed: "4.1 (4.1)")
            XCTAssertEqual(copy.title, "Studio has an update")
            for part in ["Reader is now 4.1", "Studio is still on 3.1", "Anything open in Studio closes"] {
                XCTAssertTrue(copy.message.contains(part))
            }
            XCTAssertEqual(copy.message.contains("password"), id != "test.app")
            XCTAssertEqual(copy.message.contains("Always Allow"), id != "test.app")
        }
    }
}
