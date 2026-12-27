import XCTest
@testable import ClonelyKit

final class PlainLanguageTests: XCTestCase {
    private let technical = [
        "plist", "codesign", "errno", "exit", "status", "domain", "code ", "bundle", "binary", "launcher", "electron",
        "--", "/Users", "/Applications", ".app", "CFBundle", "nil", "null", "error", "posix", "com.", "io.",
    ]

    private func assertPlain(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        for word in technical {
            XCTAssertNil(text.range(of: word, options: .caseInsensitive), "\"\(word)\" in: \(text)", file: file, line: line)
        }
        XCTAssertTrue(text.hasSuffix("."), text, file: file, line: line)
        XCTAssertGreaterThan(text.count, 15, text, file: file, line: line)
    }

    func testEveryErrorOfOursReadsLikeAdvice() {
        let errors: [Error] = [
            SourceInspectionError.unreadableMetadata, SourceInspectionError.requiredField("CFBundleIdentifier"),
            SourceInspectionError.unsupportedRuntime("Music"), SourceInspectionError.alreadyClone("Claude"),
            SourceInspectionError.notYetOpened("Claude"), SourceInspectionError.iPadApp("Notes"), SourceInspectionError.appStore("Slack"),
            SourceInspectionError.nativeAppStore("WhatsApp"), SourceInspectionError.browser("Google Chrome"),
            SourceInspectionError.sharesData("Antigravity"), SourceInspectionError.unsupportedDiscord, SourceInspectionError.olderDiscord,
            CloneBuildError.signingToolError(1, "/Applications/X.app: errSecInternalComponent"),
            CloneBuildError.nameInUse("Claude"), CloneBuildError.missingCopyMetadata("/Users/x/Info.plist"),
            CloneBuildError.startedMeanwhile("Claude Work"), CloneBuildError.invalidName("Enter another name."),
            CloneStoreError.unsafeProfileKey("../x"), CloneStoreError.trashFailed("x.app"),
            BundleCopyError.copyPathTaken("/Applications/X.app"), BundleCopyError.unusualLayout("Claude"),
            CloneBuildError.failedCheck("Claude"),
            ArtworkError.invalidPicture(URL(fileURLWithPath: "/Users/x/a.txt")), ArtworkError.conversionError,
            OriginalAppError.missing("Claude"), ClonelyInstallError.damaged,
        ]
        for error in errors { assertPlain(PlainLanguage.explain(error)) }
    }

    func testSystemErrorsAreTranslated() {
        func cocoa(_ code: Int, underlying: NSError? = nil) -> NSError {
            NSError(domain: NSCocoaErrorDomain, code: code, userInfo: underlying.map { [NSUnderlyingErrorKey: $0] } ?? [:])
        }
        func posix(_ code: Int32) -> NSError { NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
        let cases: [(NSError, String)] = [
            (cocoa(NSFileWriteOutOfSpaceError), "storage space"), (posix(ENOSPC), "storage space"),
            (cocoa(512, underlying: posix(ENOSPC)), "storage space"),
            (cocoa(NSFileWriteNoPermissionError), "App Management"), (posix(EPERM), "App Management"),
            (cocoa(NSFileReadNoSuchFileError), "still installed"), (posix(EROFS), "Applications folder"),
            (NSError(domain: NSURLErrorDomain, code: -1009), "internet connection"),
        ]
        for (error, expected) in cases {
            let text = PlainLanguage.explain(error)
            XCTAssertTrue(text.contains(expected), text)
            assertPlain(text)
        }
    }

    func testUnknownErrorsNeverLeakTheirDetails() {
        let error = NSError(domain: "com.secret.thing", code: -42, userInfo: [
            NSLocalizedDescriptionKey: "/Users/me/Library/x failed (0x8badf00d)",
        ])
        XCTAssertEqual(PlainLanguage.explain(error), PlainLanguage.tryAgain)
        XCTAssertEqual(PlainLanguage.explain(error, otherwise: "Do this instead."), "Do this instead.")
    }

    func testNameProblemsArePlain() {
        for name in ["a/b", ".x", "a\nb", String(repeating: "x", count: 300)] {
            assertPlain(CloneName.problem(with: name) ?? "")
        }
    }
}
