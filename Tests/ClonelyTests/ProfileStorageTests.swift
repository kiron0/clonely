import XCTest
@testable import ClonelyKit

final class ProfileStorageTests: BundleTestCase {
    func testFinderCopySharesOneRowAndBlocksAmbiguousChanges() throws {
        let source = try example()
        let main = try install(source)
        let copy = output.appending(path: "A Finder Copy.app")
        try files.copyItem(at: main, to: copy)
        let item = try XCTUnwrap(library.first)
        XCTAssertEqual(library.count, 1)
        XCTAssertEqual(item.installedBundle.resolvingSymlinksInPath().path, main.resolvingSymlinksInPath().path)
        try CloneData.prepare(item.browserData)
        XCTAssertThrowsError(try install(source, label: "Renamed")) { error in
            guard case CloneStoreError.conflictingCopies = error else { return XCTFail("Unexpected error \(error)") }
        }
        XCTAssertThrowsError(try CloneStore.trashInstallation(item, removeProfile: true) { _ in XCTFail("Unexpected removal") })
        XCTAssertTrue(files.fileExists(atPath: item.browserData.path))
        try files.removeItem(at: copy)
        XCTAssertEqual(try install(source, label: "Renamed").lastPathComponent, "Renamed.app")
    }

    func testStaleRemovalCannotTrashReplacementOrData() throws {
        let source = try example()
        let app = try install(source)
        let item = try XCTUnwrap(library.first)
        try CloneData.prepare(item.browserData)
        try files.removeItem(at: app)
        try files.copyItem(at: source, to: app)
        XCTAssertThrowsError(try CloneStore.trashInstallation(item, removeProfile: true) { _ in XCTFail("Unexpected removal") })
        XCTAssertTrue(files.fileExists(atPath: item.browserData.path))
        XCTAssertTrue(files.fileExists(atPath: app.path))
    }

    func testScanRejectsUnsafeKeysAndUnrelatedOrUnfinishedApps() throws {
        let original = try example(links: ["orchid"])
        let saved = try install(original, key: "studio-2")
        let info = try metadata(saved)
        try TestBundles.createSampleBundle(named: "Neighbor", applicationID: "test.neighbor", electron: false, in: output)
        for (offset, key) in ["", "../../other", "Bad Key/..", "two--parts", ".hidden", "valid"].enumerated() {
            let title = key == "valid" ? ".clonely-staging-valid" : "Invalid\(offset)"
            let folder = output.appending(path: title + ".app/Contents")
            try TestBundles.directory(folder)
            var fields = info
            fields[ClonelyPlistKey.cloneSlug] = key
            try TestBundles.save(fields, in: folder)
        }
        let scanned = library
        XCTAssertEqual(scanned.map(\.profileKey), ["studio-2"])
        let item = try XCTUnwrap(scanned.first)
        XCTAssertEqual(item.name, "Studio")
        XCTAssertEqual(item.sourceID, "test.clonely.orchid")
        XCTAssertEqual(item.linkSchemes, ["orchid"])
        XCTAssertEqual(item.browserData.path, tmp.path + "/Library/Application Support/Clonely/studio-2/data")
        XCTAssertEqual(item.copiedRelease, "1.0 (100)")
        XCTAssertEqual(item.applicationID, "io.coreify.clonely.studio-2")
    }

    func testBrandedFrameworkKeepsOnlyAppLinksAcrossDiskAndLibrary() throws {
        let app = try TestBundles.createSampleBundle(named: "Branded", applicationID: "test.branded", electron: false,
                                                brandedFramework: true, schemes: ["brand", "http", "https"], in: tmp)
        let result = try install(app)
        let groups = try XCTUnwrap(metadata(result)["CFBundleURLTypes"] as? [[String: Any]])
        XCTAssertEqual(groups.compactMap { $0["CFBundleURLSchemes"] as? [String] }, [["brand"]])
        XCTAssertEqual(library.first?.linkSchemes, ["brand"])
    }

    func testSizeCombinesBrowserAndCommandLineData() throws {
        _ = try install(example())
        let item = try XCTUnwrap(library.first)
        XCTAssertEqual(CloneStore.allocatedBytes(of: item), 0)
        let parent = item.browserData.deletingLastPathComponent()
        var minimum: Int64 = 0
        for (path, size) in [("data/browser", 2048), ("codex-home/session", 8192)] {
            let destination = parent.appending(path: path)
            try TestBundles.directory(destination.deletingLastPathComponent())
            try Data(count: size).write(to: destination)
            minimum += Int64(size)
            XCTAssertGreaterThanOrEqual(CloneStore.allocatedBytes(of: item), minimum)
        }
    }

    func testDeletingAnAppHonorsTheProfileChoice() throws {
        let source = try example()
        for purge in [false, true] {
            let app = try install(source, key: "choice-\(purge)")
            let item = try XCTUnwrap(library.first)
            try CloneData.prepare(item.browserData)
            try CloneStore.trashInstallation(item, removeProfile: purge, trash: files.removeItem)
            XCTAssertFalse(files.fileExists(atPath: app.path))
            XCTAssertEqual(files.fileExists(atPath: item.browserData.path), !purge)
        }
    }

    func testDeleteIncludingDataRemovesWhatMacOSKeptForTheClone() throws {
        _ = try install(example())
        let inst = try XCTUnwrap(self.library.first)
        let library = tmp.appendingPathComponent("Library")
        let own = CloneData.systemLeftovers(applicationID: inst.applicationID, library: library)
        let other = library.appendingPathComponent("Caches/io.coreify.clonely.studio-2")
        for url in own + [other] { try files.createDirectory(at: url, withIntermediateDirectories: true) }
        try CloneData.prepare(inst.browserData)
        try CloneStore.trashInstallation(inst, removeProfile: true, trash: files.removeItem)
        for url in own { XCTAssertFalse(files.fileExists(atPath: url.path), url.path) }
        XCTAssertTrue(files.fileExists(atPath: other.path), "another clone's caches stay")
    }

    func testDeleteNeverFallsBackToPermanentRemoval() throws {
        struct NoTrash: Error {}
        _ = try install(example())
        let inst = try XCTUnwrap(self.library.first)
        try CloneData.prepare(inst.browserData)
        XCTAssertThrowsError(try CloneStore.trashInstallation(inst, removeProfile: true, trash: { _ in throw NoTrash() }))
        XCTAssertTrue(files.fileExists(atPath: inst.installedBundle.path))
        XCTAssertTrue(files.fileExists(atPath: inst.browserData.path))
    }

    func testDataFoldersArePrivate() throws {
        let browserData = tmp.appendingPathComponent("Clonely/a/data")
        try files.createDirectory(at: browserData, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o755])
        try CloneData.prepare(browserData)
        for url in [browserData, browserData.deletingLastPathComponent()] {
            let mode = try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode, 0o700, url.path)
        }
    }

    func testInterruptedSwapIsRestored() throws {
        let installed = try install(example())
        let backup = output.appending(path: ".clonely-previous-studio.app")
        try files.moveItem(at: installed, to: backup)
        CloneStore.recoverInterruptedBuilds(in: output)
        XCTAssertTrue(library.isEmpty)
        CloneStore.recoverInterruptedBuilds(in: output, now: Date().addingTimeInterval(120))
        XCTAssertEqual(library.map(\.name), ["Studio"])
    }

    func testAbandonedBuildsAreRemoved() throws {
        _ = try install(example())
        let abandoned = output.appending(path: ".clonely-staging-studio.app")
        try TestBundles.directory(abandoned)
        CloneStore.recoverInterruptedBuilds(in: output)
        XCTAssertTrue(files.fileExists(atPath: abandoned.path))
        CloneStore.recoverInterruptedBuilds(in: output, now: Date().addingTimeInterval(7200))
        XCTAssertFalse(files.fileExists(atPath: abandoned.path))
        XCTAssertEqual(library.count, 1)
    }
}
