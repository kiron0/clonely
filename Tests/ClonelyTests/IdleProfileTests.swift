import XCTest
@testable import ClonelyKit

final class IdleProfileTests: BundleTestCase {
    func testInstallingDoesNotStartAnApplication() async throws {
        _ = try install(example())
        let fresh = try XCTUnwrap(library.first)
        XCTAssertFalse(CloneRuntime.hasLiveProcess(fresh))
        XCTAssertTrue(CloneRuntime.liveProcesses(for: fresh).isEmpty)
        let stopped = await CloneRuntime.stopProcesses(fresh, timeout: 0)
        XCTAssertTrue(stopped)
    }
}
