import XCTest
@testable import ClonelyKit

final class ProcessLifetimeTests: XCTestCase {
    func testProcessProbeTracksTheSameChildAcrossExit() throws {
        let child = try Process.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"])
        let id = child.processIdentifier
        XCTAssertFalse(ProcessLifetime.didStop(pid: id, isTerminated: false))
        child.terminate()
        child.waitUntilExit()
        XCTAssertTrue(ProcessLifetime.didStop(pid: id, isTerminated: false))
    }

    func testInvalidAndProtectedIdentifiersRespectWorkspaceState() {
        for id: pid_t in [-1, 0, 1] {
            for reported in [false, true] {
                XCTAssertEqual(ProcessLifetime.didStop(pid: id, isTerminated: reported), reported)
            }
        }
    }
}
