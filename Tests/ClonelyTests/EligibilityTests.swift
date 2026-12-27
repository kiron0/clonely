import XCTest
@testable import ClonelyKit

final class EligibilityTests: BundleTestCase {
    private func rejection(_ input: URL, _ reason: SourceInspectionError) {
        XCTAssertThrowsError(try SourceInspection.readSource(input)) { XCTAssertEqual($0 as? SourceInspectionError, reason) }
    }

    func testSupportedBundlesAndPrivateLinks() throws {
        let links = ["orchid", "HTTP", "HTTPS", "msauth.studio"]
        let standard = try example(links: links)
        let custom = try TestBundles.createSampleBundle(named: "Branded", applicationID: "test.clonely.branded", electron: false,
                                                    brandedFramework: true, schemes: links, in: tmp)
        for location in [standard, custom] {
            let title = location.deletingPathExtension().lastPathComponent
            let expected = SourceBundle(url: location, applicationID: "test.clonely." + title.lowercased(), name: title,
                                     executable: title, linkSchemes: ["orchid", "msauth.studio"])
            XCTAssertTrue(SourceInspection.containsElectron(location))
            XCTAssertEqual(try SourceInspection.readSource(location), expected)
        }
        rejection(try install(standard), .alreadyClone("Orchid"))
    }

    func testArchivesAloneAndIncompleteBundlesAreUnsupported() throws {
        let plain = try example("Utility", electron: false)
        XCTAssertFalse(SourceInspection.containsElectron(plain))
        rejection(plain, .unsupportedRuntime("Utility"))
        let assets = plain.appending(path: "Contents/Resources")
        try TestBundles.directory(assets)
        try Data().write(to: assets.appending(path: "app.asar"))
        XCTAssertFalse(SourceInspection.containsElectron(plain))
        try TestBundles.directory(output)
        rejection(output, .unreadableMetadata)
    }

    func testFirstOpenAndExecutableValidation() throws {
        let sample = try example()
        for flag in ["0181", "01c1"] {
            let value = flag + ";00000000;Safari;"
            XCTAssertEqual(setxattr(sample.path, "com.apple.quarantine", value, value.utf8.count, 0, 0), 0)
            if flag == "0181" { rejection(sample, .notYetOpened("Orchid")) }
            else { XCTAssertNoThrow(try SourceInspection.readSource(sample)) }
        }
        var fields = try metadata(sample)
        for invalid in ["../../bin/sh", "", ".", ".."] {
            fields["CFBundleExecutable"] = invalid
            try TestBundles.save(fields, in: sample.appending(path: "Contents"))
            rejection(sample, .requiredField("CFBundleExecutable"))
        }
    }

    func testExplainsAppsThatCannotBeCopied() throws {
        let store = try TestBundles.createSampleBundle(named: "Store", applicationID: "com.x.store", electron: true, in: tmp)
        let receipt = store.appendingPathComponent("Contents/_MASReceipt")
        try FileManager.default.createDirectory(at: receipt, withIntermediateDirectories: true)
        try Data().write(to: receipt.appendingPathComponent("receipt"))
        XCTAssertThrowsError(try SourceInspection.readSource(store)) { XCTAssertEqual($0 as? SourceInspectionError, .appStore("Store")) }

        let pad = tmp.appendingPathComponent("Pad.app")
        try FileManager.default.createDirectory(at: pad.appendingPathComponent("WrappedBundle"), withIntermediateDirectories: true)
        XCTAssertThrowsError(try SourceInspection.readSource(pad)) { XCTAssertEqual($0 as? SourceInspectionError, .iPadApp("Pad")) }
    }

    func testSurveyListsEveryAppWithAReasonWhenItCannotBeCopied() throws {
        let folder = tmp.appendingPathComponent("Apps")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let good = try TestBundles.createSampleBundle(named: "Good", applicationID: "com.x.good", electron: true, in: folder)
        try TestBundles.createSampleBundle(named: "Native", applicationID: "com.x.native", electron: false, in: folder)
        try CloneBuilder(launcherTool: URL(fileURLWithPath: "/bin/ls")).installCopy(
            CloneSpec(name: "Good Two", profileKey: "good-two", originalApp: try SourceInspection.readSource(good)),
            artwork: .marked(.systemBlue), in: folder)
        let apps = InstalledApps.survey(in: [folder])
        XCTAssertEqual(apps.map(\.name), ["Good", "Native"], "clones are left out")
        XCTAssertEqual(apps.map(\.isSupported), [true, false])
        XCTAssertEqual(apps[0].version, "1.0")
        XCTAssertTrue(try XCTUnwrap(apps[1].obstacle).hasPrefix("Native can\u{2019}t be cloned."))
    }

    func testAppStoreAppsAreNamedAsSuchEvenWhenTheyAreNative() throws {
        let native = try example("Chat", electron: false)
        let receipt = native.appending(path: "Contents/_MASReceipt")
        try TestBundles.directory(receipt)
        try Data().write(to: receipt.appending(path: "receipt"))
        rejection(native, .nativeAppStore("Chat"))
        XCTAssertFalse(SourceInspectionError.nativeAppStore("Chat").explanation.contains("website"))
    }

    func testBrowsersPointToTheirProfiles() throws {
        for id in ["com.google.Chrome", "com.google.Chrome.canary", "com.microsoft.edgemac.Beta", "com.brave.Browser", "org.mozilla.firefox"] {
            let app = try TestBundles.createSampleBundle(named: id, applicationID: id, electron: false, in: tmp)
            rejection(app, .browser(id))
        }
        let page = try TestBundles.createSampleBundle(named: "Mail", applicationID: "com.google.Chrome.app.abc", electron: false, in: tmp)
        rejection(page, .unsupportedRuntime("Mail"))
        XCTAssertEqual(SourceInspectionError.browser("Google Chrome").explanation,
                       "Clonely doesn\u{2019}t support Google Chrome. For a second account, add a profile in Google Chrome.")
        XCTAssertFalse(SourceInspectionError.unsupportedRuntime("Music").explanation.contains("sign-in"))
    }
}
