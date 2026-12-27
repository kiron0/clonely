import XCTest
@testable import ClonelyKit

private actor TestReleases: ReleaseProvider {
    private var responses: [String?]
    private(set) var requests = 0

    init(_ tags: [String?]) { responses = tags }

    func fetchPublication() async throws -> PublishedRelease {
        requests += 1
        guard !responses.isEmpty, let tag = responses.removeFirst() else { throw URLError(.timedOut) }
        return .init(tag: tag, page: URL(string: "https://github.com/kiron0/clonely/releases")!)
    }
}

@MainActor
final class UpdateScheduleTests: XCTestCase {
    private var time = Date(timeIntervalSince1970: 1_700_000_000)
    private var storage: UserDefaults!

    override func setUp() async throws { storage = try TestBundles.temporaryDefaults(for: self) }

    private func session(_ releases: TestReleases) -> ReleaseMonitor {
        .init(provider: releases, installed: "3", preferences: storage, clock: { self.time })
    }

    func testLimitedRequestsDoNotShowAnUpdateOrClaimToBeCurrent() async {
        struct LimitedFeed: ReleaseProvider {
            func fetchPublication() async throws -> PublishedRelease { throw ReleaseLookupError.requestThrottled }
        }
        let model = ReleaseMonitor(provider: LimitedFeed(), installed: "1.0", preferences: storage, clock: { self.time })
        await model.requestLatestRelease()
        XCTAssertEqual(model.lookupState, .throttled)
        XCTAssertNil(model.offer)
        XCTAssertEqual(storage.object(forKey: ReleaseMonitor.checkedKey) as? Date,
                       time.addingTimeInterval(ReleaseMonitor.retryInterval - ReleaseMonitor.pollInterval))
    }

    func testDailyBoundaryAndClockReset() async {
        let server = TestReleases(["3", "3.1", "3.2"])
        let model = session(server)
        for (step, expected) in [(0, 1), (86399, 1), (1, 2), (-500, 3)] {
            time.addTimeInterval(Double(step))
            await model.pollWhenScheduled()
            let count = await server.requests
            XCTAssertEqual(count, expected)
            XCTAssertEqual(model.offer?.version, [nil, "3.1", "3.2"][expected - 1])
        }
    }

    func testOfflineRetryAtOneHourAndNoOfferForExistingVersion() async {
        let model = session(TestReleases([nil, "3.0", "2.8"]))
        for (seconds, state) in [(0, ReleaseMonitor.Status.unreachable), (3599, .unreachable), (1, .current), (86400, .current)] {
            time.addTimeInterval(Double(seconds))
            await model.pollWhenScheduled()
            XCTAssertEqual(model.lookupState, state)
            XCTAssertNil(model.offer)
        }
    }

    func testDismissalFollowsOneReleaseAcrossSessions() async {
        let server = TestReleases(["4", "4", "4", "5"])
        let first = session(server)
        await first.pollWhenScheduled()
        XCTAssertEqual(first.offer?.version, "4")
        first.hideOffer()
        XCTAssertNil(first.offer)
        let next = session(server)
        time.addTimeInterval(86401)
        await next.pollWhenScheduled()
        XCTAssertNil(next.offer)
        await next.requestLatestRelease()
        XCTAssertEqual(next.offer?.version, "4")
        next.hideOffer()
        time.addTimeInterval(86401)
        await next.pollWhenScheduled()
        XCTAssertEqual(next.offer?.version, "5")
    }

    func testManualRequestBypassesBothScheduleAndOptOut() async {
        let server = TestReleases(["3.9", "4"])
        let first = session(server)
        XCTAssertTrue(first.pollsForReleases)
        first.pollsForReleases = false
        let next = session(server)
        XCTAssertFalse(next.pollsForReleases)
        await next.pollWhenScheduled()
        let count = await server.requests
        XCTAssertEqual(count, 0)
        XCTAssertNil(next.offer)
        await next.requestLatestRelease()
        XCTAssertEqual(next.offer?.version, "3.9")
        await next.requestLatestRelease()
        XCTAssertEqual(next.offer?.version, "4")
    }

    func testAskingDuringABackgroundCheckStillShowsAHiddenVersion() async {
        final class SlowFeed: ReleaseProvider, @unchecked Sendable {
            var release: CheckedContinuation<Void, Never>?
            func fetchPublication() async throws -> PublishedRelease {
                await withCheckedContinuation { release = $0 }
                return .init(tag: "4", page: URL(string: "https://github.com/kiron0/clonely/releases")!)
            }
        }
        storage.set("4", forKey: "update.dismissedVersion")
        let feed = SlowFeed()
        let model = ReleaseMonitor(provider: feed, installed: "3", preferences: storage, clock: { self.time })
        let background = Task { await model.pollWhenScheduled() }
        while feed.release == nil { await Task.yield() }
        XCTAssertEqual(model.lookupState, .checking)
        await model.requestLatestRelease()
        feed.release?.resume()
        await background.value
        XCTAssertEqual(model.offer?.version, "4")
    }
}
