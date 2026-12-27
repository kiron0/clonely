import XCTest
@testable import ClonelyKit

final class CopyIsolationTests: BundleTestCase {
    func testBothCopyPathsPreserveAnExistingSourceAndDestination() throws {
        let source = tmp.appending(path: "input")
        try TestBundles.directory(source.appending(path: "nested"))
        let relative = "nested/sample.txt"
        try Data([1]).write(to: source.appending(path: relative))
        for apfs in [true, false] {
            let replica = tmp.appending(path: String(apfs))
            try BundleCopy.replicate(source, to: replica, sharingBlocks: apfs)
            let file = replica.appending(path: relative)
            XCTAssertEqual(try Data(contentsOf: file), Data([1]))
            try Data([2]).write(to: file)
            XCTAssertThrowsError(try BundleCopy.replicate(source, to: replica))
            XCTAssertEqual(try Data(contentsOf: file), Data([2]))
            XCTAssertEqual(try Data(contentsOf: source.appending(path: relative)), Data([1]))
        }
    }

    func testAttributeCleanupIncludesRootAndNestedFiles() throws {
        let app = try example()
        let entries = [app, app.appending(path: "Contents/Info.plist")]
        let key = "com.apple.quarantine", record = "0083;12345678;Safari;"
        for item in entries {
            XCTAssertEqual(setxattr(item.path, key, record, record.utf8.count, 0, 0), 0)
        }
        BundleCopy.clearCopyAttributes(at: app)
        for item in entries { XCTAssertEqual(getxattr(item.path, key, nil, 0, 0, 0), -1) }
    }

    func testSigningListSkipsSubfolders() throws {
        let folder = tmp.appending(path: "tools")
        XCTAssertTrue(BundleCopy.standaloneExecutables(in: folder).isEmpty)
        try TestBundles.directory(folder.appending(path: "sub"))
        try files.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: folder.appending(path: "tool"))
        try Data("#!/bin/sh".utf8).write(to: folder.appending(path: "script"))
        XCTAssertEqual(BundleCopy.standaloneExecutables(in: folder).map(\.lastPathComponent), ["script", "tool"])
    }
}
