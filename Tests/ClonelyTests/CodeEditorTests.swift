import AppKit
import XCTest
@testable import ClonelyKit

final class CodeEditorTests: BundleTestCase {
    private func editor(_ title: String, id: String, product: String? = #"{"dataFolderName": ".editor"}"#) throws -> URL {
        let app = try TestBundles.createSampleBundle(named: title, applicationID: id, electron: true, in: tmp)
        let folder = app.appending(path: "Contents/Resources/app")
        try TestBundles.directory(folder)
        if let product { try Data(product.utf8).write(to: folder.appending(path: "product.json")) }
        return app
    }

    private func open(_ copy: URL) throws {
        let task = Process()
        task.executableURL = copy.appending(path: "Contents/MacOS/clonely-launcher")
        task.environment = ["HOME": tmp.path, "VSCODE_PORTABLE": "/wrong", "COPILOT_HOME": "/wrong"]
        try task.run()
        task.waitUntilExit()
        XCTAssertEqual(task.terminationStatus, 0)
    }

    private func matchInstalledRelease(_ source: URL) throws {
        guard let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: CodeEditor.bundleID),
              let fields = ClonePlist.bundleMetadata(of: installed),
              let release = fields["CFBundleShortVersionString"] as? String, let build = fields["CFBundleVersion"] as? String else { return }
        try TestBundles.changeSampleRelease(of: source, short: release, build: build)
    }

    private func makeClone() throws -> (copy: URL, root: URL) {
        let source = try editor("Code", id: CodeEditor.bundleID)
        let binary = source.appending(path: "Contents/MacOS/Code")
        let script = try String(contentsOf: binary, encoding: .utf8) + "\necho \"$VSCODE_PORTABLE|$COPILOT_HOME\" > \"$root/editor.txt\"\n"
        try Data(script.utf8).write(to: binary)
        try matchInstalledRelease(source)
        let launcher = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appending(path: ClonePlist.bootstrapName)
        let job = CloneSpec(name: "Studio", profileKey: "studio", originalApp: try SourceInspection.readSource(source))
        let copy = try CloneBuilder(launcherTool: launcher).installCopy(job, artwork: .sourceArtwork, in: output)
        let lock = LinkOwnership.leaseFile(userHome: tmp.path)
        addTeardownBlock {
            let record = try? String(contentsOf: lock, encoding: .utf8)
            if let id = record?.split(separator: " ").first.flatMap({ pid_t($0) }), id > 1 { kill(id, SIGTERM) }
        }
        return (copy, CloneData.profileRoot(tmp.path).appending(path: "studio"))
    }

    func testAppsThatShareDataWithTheirCopiesAreRefused() throws {
        for (title, id, product) in [("Antigravity", "com.google.antigravity", nil), ("Antigravity IDE", "com.google.antigravity-ide", nil),
                                     ("Editor", "test.editor", #"{"dataFolderName": ".editor"}"#)] as [(String, String, String?)] {
            let app = try editor(title, id: id, product: product)
            XCTAssertThrowsError(try SourceInspection.readSource(app), title) {
                XCTAssertEqual($0 as? SourceInspectionError, .sharesData(title))
            }
            let listed = try XCTUnwrap(AppSupport(app))
            XCTAssertFalse(listed.isSupported)
            XCTAssertTrue(try XCTUnwrap(listed.obstacle).hasPrefix("\(title) can\u{2019}t be cloned."))
        }
    }

    func testVSCodeAndUnrelatedAppsAreStillSupported() throws {
        XCTAssertNoThrow(try SourceInspection.readSource(editor("Code", id: CodeEditor.bundleID)))
        for (title, product) in [("Notes", #"{"name": "notes"}"#), ("Mail", "not json")] {
            XCTAssertNoThrow(try SourceInspection.readSource(editor(title, id: "test." + title, product: product)), title)
        }
    }

    func testEveryVSCodeFolderIsInsideTheClone() throws {
        let (copy, root) = try makeClone()
        try open(copy)
        let args = try String(contentsOf: output.appending(path: "args.txt"), encoding: .utf8)
        for option in ["user-data-dir=\(root.path)/data", "agent-plugins-dir=\(root.path)/agent-plugins",
                       "agents-user-data-dir=\(root.path)/agents-data", "agents-extensions-dir=\(root.path)/agents-extensions"] {
            XCTAssertTrue(args.contains("--" + option), option)
        }
        XCTAssertEqual(try String(contentsOf: output.appending(path: "editor.txt"), encoding: .utf8), "\(root.path)|\(root.path)/copilot\n")
        XCTAssertEqual(try files.destinationOfSymbolicLink(atPath: root.appending(path: "user-data").path), "data")
    }

    func testTheDataLinkSurvivesReopeningAndIsMadeAgainForDuplicates() throws {
        let (copy, root) = try makeClone()
        try open(copy)
        try Data("account".utf8).write(to: root.appending(path: "data/settings.json"))
        try open(copy)
        XCTAssertEqual(try String(contentsOf: root.appending(path: "user-data/settings.json"), encoding: .utf8), "account")
        let duplicate = root.deletingLastPathComponent().appending(path: "copy")
        try CloneTransfer.copyData(from: root, to: duplicate)
        let link = duplicate.appending(path: "user-data")
        XCTAssertNil(try? files.destinationOfSymbolicLink(atPath: link.path))
        try files.createSymbolicLink(at: link, withDestinationURL: root.appending(path: "data"))
        let session = ElectronSession(sourceID: CodeEditor.bundleID, browserData: duplicate.appending(path: "data"))
        try session.prepareFolders()
        XCTAssertEqual(try files.destinationOfSymbolicLink(atPath: link.path), "data")
    }
}
