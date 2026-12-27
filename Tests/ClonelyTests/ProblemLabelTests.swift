import XCTest
@testable import ClonelyKit

final class ProblemLabelTests: XCTestCase {
    func testLabelsSayWhatFailedWithoutPersonalDetails() {
        let full = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError, userInfo: [
            NSFilePathErrorKey: "/Users/secret/x", NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC)),
        ])
        let cases: [(Error, String)] = [
            (CloneBuildError.signingToolError(3, "/Users/secret/App.app: failed"), "CloneBuildError.signingToolError 3"),
            (CloneBuildError.nameInUse("secret"), "CloneBuildError.nameInUse"),
            (CloneTransferError.originalTooOld(app: "secret", version: "secret"), "CloneTransferError.originalTooOld"),
            (CloneTransferError.wrongPassword, "CloneTransferError.wrongPassword"),
            (SourceInspectionError.sharesData("secret"), "SourceInspectionError.sharesData"),
            (OriginalAppError.missing("secret"), "OriginalAppError.missing"),
            (full, "NSCocoaErrorDomain 512 < NSPOSIXErrorDomain 28"),
        ]
        for (error, expected) in cases {
            let label = ProblemLabel.text(for: error)
            XCTAssertEqual(label, expected)
            XCTAssertFalse(label.contains("secret"))
        }
    }

    func testOnlyTheLatestDifferentProblemsAreKept() {
        for code in 1...7 { PlainLanguage.record(NSError(domain: "test", code: code)) }
        PlainLanguage.record(NSError(domain: "test", code: 5))
        XCTAssertEqual(ProblemLabel.recent, ["test 3", "test 4", "test 6", "test 7", "test 5"])
    }
}
