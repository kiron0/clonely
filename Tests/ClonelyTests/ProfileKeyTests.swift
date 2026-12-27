import XCTest
@testable import ClonelyKit

final class ProfileKeyTests: XCTestCase {
    func testEverySuggestedKeyIsSafeAndDistinct() {
        let examples = [("Café  Déjà", "cafe-deja"), (" --A._:B!! ", "a-b"), ("App", "app-clone"),
                        ("🌼", "clone"), ("Café Déjà", "cafe-deja-2"), ("Cafe Deja", "cafe-deja-3")]
        var allocated = Set<String>()
        for (title, expected) in examples {
            let key = ProfileKey.allocate(for: title, reserving: allocated)
            XCTAssertEqual(key, expected)
            XCTAssertTrue(CloneStore.acceptsProfileKey(key))
            XCTAssertTrue(allocated.insert(key).inserted)
        }
    }

    func testLongNamesLeaveRoomForTheSocketOfAnElectronApp() {
        let home = "/Users/toufiqhasankiron"
        let limit = ProfileKey.longestKey(userHome: home)
        var taken = Set<String>()
        for name in ["Visual Studio Code Client A", "Visual Studio Code Client B", String(repeating: "Long name ", count: 19)] {
            for _ in 0..<12 {
                let key = ProfileKey.allocate(for: name, reserving: taken, longest: limit)
                XCTAssertTrue(CloneStore.acceptsProfileKey(key), key)
                XCTAssertTrue(taken.insert(key).inserted, key)
                let socket = CloneData.profileRoot(home).appending(path: key + "/user-data/1.148-main.sock")
                XCTAssertLessThanOrEqual(socket.path.utf8.count, 103, key)
            }
        }
    }

    func testShortNamesAndLongHomeFoldersStillGetAUsableKey() {
        XCTAssertEqual(ProfileKey.allocate(for: "Claude Work", clones: [], userHome: "/Users/someone"), "claude-work")
        let home = "/Volumes/" + String(repeating: "h", count: 90)
        XCTAssertEqual(ProfileKey.allocate(for: "Claude Work", clones: [], userHome: home), "claude-w")
        XCTAssertEqual(ProfileKey.allocate(for: "Claude  Work", reserving: ["claude"], longest: 7), "claud-2")
    }
}
