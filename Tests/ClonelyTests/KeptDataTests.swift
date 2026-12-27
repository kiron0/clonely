import XCTest
@testable import ClonelyKit

final class KeptDataTests: BundleTestCase {
    private var root: URL { CloneData.profileRoot(tmp.path) }

    @discardableResult
    private func deleteKeepingData(_ name: String, app: String = "Orchid", date: Date = Date()) throws -> String {
        let key = ProfileKey.allocate(for: name, clones: library, userHome: tmp.path)
        let source = tmp.appending(path: app + ".app")
        _ = try install(files.fileExists(atPath: source.path) ? source : example(app), label: name, key: key)
        let clone = try XCTUnwrap(library.first { $0.profileKey == key })
        try CloneData.prepare(clone.browserData)
        try Data("account".utf8).write(to: clone.browserData.appending(path: "Cookies"))
        try CloneStore.trashInstallation(clone, removeProfile: false) { try self.files.removeItem(at: $0) }
        try KeptData.remember(clone, date: date)
        return key
    }

    private func available() -> [KeptData] { KeptData.available(userHome: tmp.path, clones: library) }

    func testANewCloneNeverLandsOnKeptData() throws {
        for (deleted, created) in [("Studio", "Studio"), ("Wörk", "Work"), ("কাজ", "বাড়ি"), ("🎉", "🌼")] {
            let old = try deleteKeepingData(deleted)
            let new = ProfileKey.allocate(for: created, clones: library, userHome: tmp.path)
            XCTAssertNotEqual(new, old, created)
            XCTAssertFalse(files.fileExists(atPath: root.appending(path: new).path), created)
        }
    }

    func testKeptDataIsOfferedOnlyForTheSameAppAndName() throws {
        let key = try deleteKeepingData("Studio")
        let kept = try XCTUnwrap(available().first)
        XCTAssertEqual(kept.profileKey, key)
        XCTAssertTrue(kept.matches(name: "studio", sourceID: "test.clonely.orchid"))
        XCTAssertFalse(kept.matches(name: "Studio", sourceID: "test.clonely.other"))
        XCTAssertFalse(kept.matches(name: "Studio 2", sourceID: "test.clonely.orchid"))
        XCTAssertFalse(kept.matches(name: "Studio", sourceID: nil))
    }

    func testTheLatestKeptDataComesFirst() throws {
        let older = try deleteKeepingData("Studio", date: Date(timeIntervalSince1970: 1))
        let newer = try deleteKeepingData("Studio", date: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(available().map(\.profileKey), [newer, older])
    }

    func testReusedDataIsNotOfferedAgainAndStaysInPlace() throws {
        let key = try deleteKeepingData("Studio")
        try XCTUnwrap(available().first).markReused(userHome: tmp.path)
        XCTAssertEqual(available(), [])
        XCTAssertTrue(files.fileExists(atPath: root.appending(path: key + "/data/Cookies").path))
    }

    func testDataWithoutARecordOrWithACloneIsNotOffered() throws {
        try CloneData.prepare(root.appending(path: "orphan/data"))
        _ = try install(example())
        let clone = try XCTUnwrap(library.first)
        try KeptData.remember(clone)
        XCTAssertFalse(files.fileExists(atPath: root.appending(path: clone.profileKey).path))
        try CloneData.prepare(clone.browserData)
        try KeptData.remember(clone)
        XCTAssertEqual(available(), [])
    }

    func testTheRecordStaysOutOfDuplicates() throws {
        let key = try deleteKeepingData("Studio")
        let copy = root.appending(path: "copy")
        try CloneTransfer.copyData(from: root.appending(path: key), to: copy)
        XCTAssertEqual(try files.contentsOfDirectory(atPath: copy.path), ["data"])
    }

    func testOnlyDataFromDeletedClonesCanBeDeleted() throws {
        let deleted = try deleteKeepingData("Studio")
        let moved = try install(try XCTUnwrap(self.source("Orchid")), label: "Moved", key: "moved")
        try CloneData.prepare(root.appending(path: "moved/data"))
        let folder = output.appending(path: "Work")
        try TestBundles.directory(folder)
        try files.moveItem(at: moved, to: folder.appending(path: moved.lastPathComponent))
        let found = Leftovers.find(userHome: tmp.path, clones: library) { _ in false }
        XCTAssertEqual(found.deletable.map(\.lastPathComponent), [deleted])
        XCTAssertEqual(found.unclaimed.map(\.lastPathComponent), ["moved"])
    }

    func testDataInUseIsNeverDeletableEvenWithARecord() throws {
        let key = try deleteKeepingData("Studio")
        let found = Leftovers.find(userHome: tmp.path, clones: library) { $0 == key }
        XCTAssertEqual(found.deletable, [])
        XCTAssertEqual(found.unclaimed.map(\.lastPathComponent), [key])
    }

    func testACloneOutsideTheApplicationsFolderIsStillInUse() throws {
        let key = "moved-" + UUID().uuidString.lowercased()
        XCTAssertFalse(CloneRuntime.isInUse(profileKey: key, userHome: tmp.path))
        let app = try install(example(), label: "Moved", key: key)
        XCTAssertTrue(CloneRuntime.owns(app, profileKey: key))
        XCTAssertFalse(CloneRuntime.owns(app, profileKey: "other"))
        let trash = tmp.appending(path: ".Trash")
        try TestBundles.directory(trash)
        let discarded = trash.appending(path: app.lastPathComponent)
        try files.moveItem(at: app, to: discarded)
        XCTAssertFalse(CloneRuntime.owns(discarded, profileKey: key))
    }

    func testDataLeftByAHalfFailedDeleteCanBeUsedAgain() throws {
        _ = try install(example())
        let clone = try XCTUnwrap(library.first)
        try CloneData.prepare(clone.browserData)
        XCTAssertThrowsError(try CloneStore.trashInstallation(clone, removeProfile: true) { item in
            guard item.pathExtension == "app" else { throw CocoaError(.fileWriteNoPermission) }
            try self.files.removeItem(at: item)
        })
        XCTAssertEqual(available().map(\.profileKey), ["studio"])
    }

    func testAFailedDeleteLeavesNoRecordOnALivingClone() throws {
        _ = try install(example())
        let clone = try XCTUnwrap(library.first)
        try CloneData.prepare(clone.browserData)
        XCTAssertThrowsError(try CloneStore.trashInstallation(clone, removeProfile: false) { _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertEqual(try files.contentsOfDirectory(atPath: root.appending(path: "studio").path), ["data"])
    }

    private func source(_ name: String) -> URL? {
        let app = tmp.appending(path: name + ".app")
        return files.fileExists(atPath: app.path) ? app : nil
    }
}
