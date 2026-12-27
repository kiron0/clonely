import XCTest
import AppKit
@testable import ClonelyKit

class BundleTestCase: XCTestCase {
    private(set) var tmp: URL!
    let files = FileManager.default
    var output: URL { tmp.appending(path: "wrappers") }
    var builder: CloneBuilder { .init(launcherTool: URL(fileURLWithPath: "/bin/ls")) }
    var library: [Clone] { CloneStore.discoverProfiles(installFolder: output, userHome: tmp.path) }

    override func setUpWithError() throws {
        let folder = try TestBundles.temporaryWorkspace(name)
        tmp = folder
        addTeardownBlock { TestBundles.discard(folder) }
    }

    func metadata(_ bundle: URL) throws -> [String: Any] {
        let bytes = try Data(contentsOf: bundle.appending(path: "Contents/Info.plist"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
    }

    func example(_ title: String = "Orchid", electron: Bool = true, links: [String] = []) throws -> URL {
        try TestBundles.createSampleBundle(named: title, applicationID: "test.clonely." + title.lowercased(),
                                       electron: electron, schemes: links, in: tmp)
    }

    func install(_ app: URL, label: String = "Studio", key: String = "studio") throws -> URL {
        let request = CloneSpec(name: label, profileKey: key, originalApp: try SourceInspection.readSource(app))
        return try builder.installCopy(request, artwork: .marked(.systemPurple), in: output)
    }
}

enum TestBundles {
    private static let disk = FileManager.default

    static func directory(_ path: URL) throws {
        try disk.createDirectory(at: path, withIntermediateDirectories: true)
    }

    static func save(_ values: [String: Any], in directory: URL) throws {
        let xml = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        try xml.write(to: directory.appending(path: "Info.plist"), options: .atomic)
    }

    private static func executable(_ path: URL) throws {
        try disk.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: path)
    }

    enum Extra { case nestedCode, profile, documents, icon }

    @discardableResult
    static func createSampleBundle(named title: String, applicationID identifier: String, electron: Bool,
                            brandedFramework: Bool = false, schemes: [String] = [], extras: Set<Extra> = [],
                            assetName: String? = nil, in root: URL) throws -> URL {
        let bundle = root.appending(path: title + ".app")
        let base = bundle.appending(path: "Contents", directoryHint: .isDirectory)
        let binaries = base.appending(path: "MacOS")
        let assets = base.appending(path: "Resources")
        try directory(binaries)
        var info: [String: Any] = [
            "CFBundlePackageType": "APPL", "CFBundleExecutable": title, "CFBundleIdentifier": identifier,
            "CFBundleName": title, "CFBundleVersion": "100", "CFBundleShortVersionString": "1.0"
        ]
        info["CFBundleIconName"] = assetName
        if schemes.count > 0 {
            info["CFBundleURLTypes"] = [["CFBundleURLSchemes": schemes, "CFBundleURLName": title]]
        }
        if extras.contains(.documents) {
            info["CFBundleDocumentTypes"] = [["CFBundleTypeExtensions": ["sample"], "CFBundleTypeName": "Sample"]]
        }
        if extras.contains(.icon) {
            try directory(assets)
            info["CFBundleIconFile"] = "icon.icns"
            try ProfileArtwork.exportIcon(solid(64, .systemTeal), to: assets.appending(path: "icon.icns"))
        }
        try save(info, in: base)
        let probe = binaries.appending(path: title)
        let script = #"""
        #!/bin/sh
        root="$(dirname "$0")/../../.."
        printf '%s\n' "$0 $*" > "$root/args.txt"
        printf 'CODEX_HOME=%s\n' "$CODEX_HOME" > "$root/env.txt"
        """#
        try Data(script.utf8).write(to: probe)
        try disk.setAttributes([.posixPermissions: 0o755], ofItemAtPath: probe.path)
        if electron { try framework("Electron Framework", base) }
        if brandedFramework {
            try framework(title + " Framework", base)
            try directory(assets.appending(path: "codex-cli"))
            try Data().write(to: assets.appending(path: "app.asar"))
        }
        if extras.contains(.nestedCode) {
            let label = title + " Helper"
            let folder = base.appending(path: "Frameworks/\(label).app/Contents")
            try directory(folder.appending(path: "MacOS"))
            try save(["CFBundleName": label, "CFBundleIdentifier": identifier + ".helper",
                      "CFBundleExecutable": label, "CFBundlePackageType": "APPL"], in: folder)
            try executable(folder.appending(path: "MacOS/" + label))
            try executable(binaries.appending(path: title + "-native"))
        }
        if extras.contains(.profile) { try Data("test".utf8).write(to: base.appending(path: "embedded.provisionprofile")) }
        return bundle
    }

    static func createReopenProbe(at bundle: URL, applicationID: String, started: URL, reopened: URL) throws {
        try directory(bundle.deletingLastPathComponent())
        let compiler = Process()
        compiler.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile")
        compiler.arguments = ["-s", "-o", bundle.path,
                              "-e", "on run", "-e", "do shell script \"touch '\(started.path)'\"", "-e", "end run",
                              "-e", "on reopen", "-e", "do shell script \"touch '\(reopened.path)'\"", "-e", "end reopen"]
        try compiler.run()
        compiler.waitUntilExit()
        guard compiler.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        var info = try XCTUnwrap(ClonePlist.bundleMetadata(of: bundle))
        info["CFBundleIdentifier"] = applicationID
        info["LSUIElement"] = true
        try save(info, in: bundle.appending(path: "Contents"))
        try LocalSignature.signLocally(bundle)
    }

    static func solid(_ length: CGFloat, _ tint: NSColor = .white) -> NSImage {
        let size = NSSize(width: length, height: length)
        return NSImage(size: size, flipped: false) { bounds in
            tint.setFill()
            bounds.fill()
            return true
        }
    }

    private static func framework(_ label: String, _ base: URL) throws {
        let package = base.appending(path: "Frameworks/\(label).framework")
        let revision = package.appending(path: "Versions/A")
        let resources = revision.appending(path: "Resources")
        try directory(resources)
        try executable(revision.appending(path: label))
        try save(["CFBundleIdentifier": "test.clonely.framework", "CFBundleExecutable": label, "CFBundlePackageType": "FMWK"],
                 in: resources)
        for (alias, target) in [("Versions/Current", "A"), (label, "Versions/Current/" + label), ("Resources", "Versions/Current/Resources")] {
            try disk.createSymbolicLink(atPath: package.appending(path: alias).path, withDestinationPath: target)
        }
        try LocalSignature.signLocally(package)
    }

    static func changeSampleRelease(of source: URL, short release: String, build number: String) throws {
        var info = try XCTUnwrap(ClonePlist.bundleMetadata(of: source))
        info["CFBundleShortVersionString"] = release
        info["CFBundleVersion"] = number
        try save(info, in: source.appending(path: "Contents"))
    }

    static func temporaryDefaults(for test: XCTestCase) throws -> UserDefaults {
        let folder = try temporaryWorkspace(test.name)
        test.addTeardownBlock { discard(folder) }
        return try XCTUnwrap(UserDefaults(suiteName: folder.appending(path: "settings").path))
    }

    static func temporaryWorkspace(_ testName: String) throws -> URL {
        let location = disk.temporaryDirectory.appending(path: "clonely-\(testName)-\(UUID().uuidString)")
        try directory(location)
        return location
    }

    static func discard(_ folder: URL) {
        let paths = disk.enumerator(at: folder, includingPropertiesForKeys: [])?.compactMap { $0 as? URL } ?? []
        AppRegistry.forget(paths.filter { $0.pathExtension == "app" })
        try? disk.removeItem(at: folder)
    }

    static func minimalPlist(spec request: CloneSpec) -> [String: Any] {
        let source = request.originalApp
        return [
            "CFBundleName": request.name, "CFBundleExecutable": ClonePlist.bootstrapName,
            "CFBundleIdentifier": ClonelyPlistKey.cloneNamespace + request.profileKey,
            ClonelyPlistKey.cloneName: request.name, ClonelyPlistKey.cloneSlug: request.profileKey,
            ClonelyPlistKey.sourcePath: source.url.path, ClonelyPlistKey.sourceID: source.applicationID
        ]
    }
}
