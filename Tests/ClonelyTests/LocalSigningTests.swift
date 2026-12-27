import XCTest
@testable import ClonelyKit

final class LocalSigningTests: BundleTestCase {
    func testSignatureReplacementAndUnsignedInput() throws {
        let sample = tmp.appending(path: "sample")
        try Data("echo hello".utf8).write(to: sample)
        XCTAssertNil(LocalSignature.signingStyle(sample))
        try files.removeItem(at: sample)
        try files.copyItem(at: URL(fileURLWithPath: "/bin/cat"), to: sample)
        XCTAssertEqual(LocalSignature.signingStyle(sample), "signed")
        try LocalSignature.signLocally(sample)
        XCTAssertEqual(LocalSignature.signingStyle(sample), "adhoc")
    }

    func testMissingInputReportsFailureStatus() {
        XCTAssertThrowsError(try LocalSignature.signLocally(tmp.appending(path: "absent"))) { failure in
            guard case let CloneBuildError.signingToolError(status, _) = failure else { return XCTFail(String(describing: failure)) }
            XCTAssertNotEqual(status, 0)
        }
    }
}
