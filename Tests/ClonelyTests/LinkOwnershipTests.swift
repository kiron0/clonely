import XCTest
@testable import ClonelyKit

final class LinkOwnershipTests: XCTestCase {
    private func owner(_ id: String, parent: String? = nil, linkSchemes: [String] = ["sign-in"]) -> LinkOwner {
        .init(applicationID: id, handlerLocation: URL(fileURLWithPath: "/Apps/\(id).app"), parentID: parent, linkSchemes: linkSchemes)
    }

    func testOnlyFamilyMembersCompeteForRegistration() {
        let links = ["sign-in", "auth"]
        let main = owner("reader", linkSchemes: links)
        let office = owner("office", parent: "reader", linkSchemes: links)
        let home = owner("home", parent: "reader")
        let unrelated = owner("external")
        let other = owner("client", parent: "external")
        func pending(_ app: LinkOwner, _ peers: [LinkOwner], _ current: [String: LinkOwner]) -> [String] {
            let common = LinkOwnership.familySchemes(of: app) { key in peers.filter { $0.linkSchemes.contains(key) } }
            return LinkOwnership.pendingRegistrations(activated: app, shared: common) { current[$0]?.handlerLocation }
        }
        let family = [main, office, home]
        XCTAssertEqual(pending(office, family, ["sign-in": main, "auth": main]), links)
        XCTAssertEqual(pending(office, family, ["sign-in": office, "auth": main]), ["auth"])
        XCTAssertEqual(pending(main, [main, home], ["sign-in": home]), ["sign-in"])
        XCTAssertEqual(pending(home, family, ["sign-in": office]), ["sign-in"])
        XCTAssertTrue(pending(main, [main], [:]).isEmpty)
        XCTAssertTrue(pending(unrelated, family + [unrelated], ["sign-in": office]).isEmpty)
        XCTAssertTrue(pending(other, family + [other], ["sign-in": main]).isEmpty)
        XCTAssertEqual(pending(home, family + [unrelated], ["sign-in": unrelated]), ["sign-in"])
    }

    func testRegistrationRequiresIdentifierAndFiltersWebURLs() {
        let expected = owner("blue", parent: "reader", linkSchemes: ["sign-in", "auth"])
        var info: [String: Any] = [ClonelyPlistKey.sourceID: "reader",
                                  "CFBundleURLTypes": [["CFBundleURLSchemes": ["sign-in"]], ["CFBundleURLSchemes": ["https", "auth"]]]]
        XCTAssertNil(LinkOwner(plist: info, handlerLocation: expected.handlerLocation))
        info["CFBundleIdentifier"] = "blue"
        XCTAssertEqual(LinkOwner(plist: info, handlerLocation: expected.handlerLocation), expected)
    }

    func testCleanupRestoresOnlyStoppedClonesWithAnInstalledParent() {
        let app = owner("main")
        let owners = ["a": owner("blue", parent: "main"), "b": owner("green", parent: "main"),
                      "c": app, "d": owner("red", parent: "gone")]
        let restore = LinkOwnership.restorationTargets(linkSchemes: Array(owners.keys), currentDefault: { owners[$0] },
                                            processIsActive: { $0 == "green" }, originalURL: { $0 == "main" ? app.handlerLocation : nil })
        XCTAssertEqual(restore, ["a": app.handlerLocation])
    }

    func testWorkerInvocationAndLockCompatibility() {
        for option in ["-psn_42", LinkOwnership.invocationFlag, ""] {
            XCTAssertEqual(LinkOwnership.requestsWorkspaceAgent(["launch", option]), option == LinkOwnership.invocationFlag)
        }
        XCTAssertFalse(LinkOwnership.requestsWorkspaceAgent(["launch"]))
        let path = LinkOwnership.leaseFile(userHome: "/tmp/example")
        XCTAssertEqual(path.path, "/tmp/example/Library/Application Support/Clonely/link-follower.lock")
        for old in ["4802\n", LinkOwnership.leaseRecord(pid: 4802, version: "2")] {
            XCTAssertEqual(LinkOwnership.supersededProcess(leaseRecord: old, current: "3"), 4802)
        }
        for ignored in ["", "\n", "NaN", "0", "-2", "1", "4802 3", "4802 7", LinkOwnership.leaseRecord(pid: 4802)] {
            XCTAssertNil(LinkOwnership.supersededProcess(leaseRecord: ignored, current: "3"))
        }
    }
}
