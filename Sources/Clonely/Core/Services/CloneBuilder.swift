import AppKit
import Security

public enum CloneBuildError: PlainError {
    case signingToolError(Int32, String)
    case nameInUse(String), missingCopyMetadata(String)
    case invalidName(String)
    case startedMeanwhile(String)
    case failedCheck(String)

    public var explanation: String {
        switch self {
        case .signingToolError:
            return "macOS couldn\u{2019}t finish preparing the clone. \(PlainLanguage.tryAgain)"
        case .nameInUse(let name):
            return "Your Applications folder already has an app called \(name). Choose another name."
        case .missingCopyMetadata:
            return "The original app looks damaged or incomplete. Download it again, then try again."
        case .invalidName(let problem):
            return problem
        case .failedCheck(let name):
            return "The clone of \(name) didn\u{2019}t pass macOS\u{2019}s safety check, so it was thrown away. If \(name) is updating, wait until it finishes, then try again."
        case .startedMeanwhile(let name):
            return "\(name) was opened while Clonely was changing it, so nothing was changed. Quit it, then try again."
        }
    }
}

public struct CloneBuilder {
    private let files = FileManager.default
    private let launcherTool: URL
    private let bootstrapRevision: String?
    private let fonts: URL?
    private let artwork: (URL) -> NSImage?

    public init(launcherTool binary: URL, bootstrapRevision revision: String? = LauncherRevision.current,
                fonts resources: URL? = nil, drawIcon render: @escaping (URL) -> NSImage? = { NSWorkspace.shared.icon(forFile: $0.path) }) {
        launcherTool = binary
        bootstrapRevision = revision
        fonts = resources
        artwork = render
    }

    public static func fontsFolder(in location: URL) -> URL {
        location.appending(path: "Contents/Resources/ClonelyFonts", directoryHint: .isDirectory)
    }

    public static func preferredApplicationsFolder() -> URL {
        let manager = FileManager.default
        let shared = URL(fileURLWithPath: "/Applications", isDirectory: true)
        guard !manager.isWritableFile(atPath: shared.path) else { return shared }
        let personal = manager.homeDirectoryForCurrentUser.appending(path: "Applications")
        try? manager.createDirectory(at: personal, withIntermediateDirectories: true)
        return personal
    }

    @discardableResult
    public func installCopy(_ request: CloneSpec, artwork selection: ArtworkChoice, in folder: URL,
                            canReplace ready: () -> Bool = { true }) throws -> URL {
        let install = try CloneInstallation(request, in: folder)
        defer { try? files.removeItem(at: install.draft) }
        try BundleCopy.replicate(request.originalApp.url, to: install.draft)
        let original = OriginalCheck(install)
        defer { original.wait() }
        try configure(install, selection)
        try install.seal(original)
        guard ready() else { throw CloneBuildError.startedMeanwhile(request.name) }
        return try install.publish()
    }

    private func configure(_ job: CloneInstallation, _ choice: ArtworkChoice) throws {
        let contents = job.draft.appending(path: "Contents")
        let metadata = contents.appending(path: "Info.plist")
        guard let fields = ClonePlist.bundleMetadata(of: job.draft) else { throw CloneBuildError.missingCopyMetadata(metadata.path) }
        let resources = contents.appending(path: "Resources")
        try files.createDirectory(at: resources, withIntermediateDirectories: true)
        let (design, style) = try installIcon(choice, for: job)
        let info = ClonePlist.metadataForCopy(fields, spec: job.request, icon: design, iconStyle: style, bootstrapRevision: bootstrapRevision)
        let xml = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try xml.write(to: metadata, options: .atomic)

        let marker = contents.appending(path: "PkgInfo")
        if !files.fileExists(atPath: marker.path) { try Data("APPL????".utf8).write(to: marker, options: .withoutOverwriting) }
        try clear(contents.appending(path: "embedded.provisionprofile"))
        let binary = contents.appending(path: "MacOS/\(ClonePlist.bootstrapName)")
        try clear(binary)
        try files.copyItem(at: launcherTool, to: binary)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        if let source = fonts, files.fileExists(atPath: source.path) {
            let folder = Self.fontsFolder(in: job.draft)
            try clear(folder)
            try files.copyItem(at: source, to: folder)
        }
        [binary, Self.fontsFolder(in: job.draft), CloneIcon.file(in: job.draft)].forEach(BundleCopy.clearCopyAttributes)
    }

    private func clear(_ location: URL) throws {
        var attributes = stat()
        if lstat(location.path, &attributes) == 0 { try files.removeItem(at: location) }
    }

    private func installIcon(_ choice: ArtworkChoice, for job: CloneInstallation) throws -> (CloneIcon, String?) {
        let output = CloneIcon.file(in: job.draft)
        try clear(output)
        let source = job.request.originalApp.url
        let saved = job.previous.flatMap { location in ClonePlist.bundleMetadata(of: location).map { (location, $0) } }
        let design: CloneIcon
        switch choice {
        case .importedImage(let picture):
            try ProfileArtwork.exportIcon(ProfileArtwork.readArtwork(at: picture), to: output)
            return (.importedImage, IconStyle.current)
        case .sourceArtwork: design = .sourceArtwork
        case let .marked(tint, text): design = .marked(tint, letter: text)
        case .reuseArtwork:
            design = saved.map { CloneIcon.of($0.0, plist: $0.1) } ?? .marked(.systemBlue, letter: "")
        }
        if design == .sourceArtwork, let file = CloneIcon.originalFile(of: source) {
            try files.copyItem(at: file, to: output)
        } else if design != .importedImage, let image = artwork(source) {
            let base = ProfileArtwork.scaledArtwork(image)
            let rendered: NSImage
            if case let .marked(tint, text) = design {
                rendered = ProfileArtwork.applyingBadge(base, color: tint, letter: text)
            } else {
                rendered = base
            }
            try ProfileArtwork.exportIcon(rendered, to: output)
        } else {
            guard let (bundle, info) = saved else { throw ArtworkError.conversionError }
            try files.copyItem(at: CloneIcon.file(in: bundle), to: output)
            return (design, info[ClonelyPlistKey.iconStyle] as? String)
        }
        return (design, IconStyle.current)
    }
}

private final class OriginalCheck: @unchecked Sendable {
    let seal: BundleSeal?
    let signed: [URL]
    private let programs: [URL]
    private let group = DispatchGroup()
    private let lock = NSLock()
    private var problem = false
    private let signing = DispatchGroup()
    private var signingProblem: Error?

    init(_ job: CloneInstallation) {
        let contents = job.draft.appending(path: "Contents")
        let helpers = job.helpers
        programs = job.programs
        signed = helpers + programs
        seal = BundleSeal(original: job.draft)
        let queue = DispatchQueue.global(qos: .userInitiated)
        queue.async(group: group) { BundleCopy.clearCopyAttributes(at: job.draft) }
        signing.enter()
        queue.async(group: group) { [self] in
            defer { signing.leave() }
            do { try LocalSignature.signLocally(helpers) } catch { lock.withLock { signingProblem = error } }
        }
        for path in seal?.nestedCode(excluding: signed.map(job.pathInContents)) ?? [] {
            queue.async(group: group) { [self] in
                if !LocalSignature.isIntact(contents.appending(path: path), includingNestedCode: true) { lock.withLock { problem = true } }
            }
        }
    }

    func wait() { group.wait() }

    func finishSigning() throws {
        signing.wait()
        if let failure = lock.withLock({ signingProblem }) { throw failure }
        try LocalSignature.signLocally(programs)
    }

    var isIntact: Bool {
        wait()
        return lock.withLock { !problem }
    }
}

private struct CloneInstallation {
    let request: CloneSpec
    let previous: URL?
    let draft, destination, rollback: URL
    private let files = FileManager.default

    init(_ spec: CloneSpec, in folder: URL) throws {
        guard CloneStore.acceptsProfileKey(spec.profileKey) else { throw CloneStoreError.unsafeProfileKey(spec.profileKey) }
        if let reason = CloneName.problem(with: spec.name) { throw CloneBuildError.invalidName(reason) }
        request = spec
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        destination = folder.appending(path: spec.name + ".app")
        previous = try CloneStore.uniqueInstallation(in: folder, key: spec.profileKey, title: spec.name)
        draft = folder.appending(path: CloneStore.stagingPrefix + spec.profileKey + "-" + UUID().uuidString + ".app")
        rollback = folder.appending(path: CloneStore.previousPrefix + spec.profileKey + ".app")
        try verifyDestination()
    }

    private func verifyDestination() throws {
        if files.fileExists(atPath: destination.path), ClonePlist.storedKey(of: destination) != request.profileKey {
            throw CloneBuildError.nameInUse(request.name)
        }
    }

    var helpers: [URL] {
        CloneStore.applications(in: draft.appending(path: "Contents/Frameworks")).sorted { $0.path < $1.path }
    }

    var programs: [URL] {
        BundleCopy.standaloneExecutables(in: draft.appending(path: "Contents/MacOS"))
            .filter { $0.lastPathComponent != ClonePlist.bootstrapName }
    }

    func pathInContents(_ item: URL) -> String {
        item.pathComponents.suffix(2).joined(separator: "/")
    }

    func seal(_ original: OriginalCheck) throws {
        try original.finishSigning()
        if try reuseSeal(of: original) { return }
        original.wait()
        try LocalSignature.signLocally(draft)
        if !LocalSignature.isIntact(draft, includingNestedCode: true) {
            throw CloneBuildError.failedCheck(request.originalApp.name)
        }
    }

    private func reuseSeal(of original: OriginalCheck) throws -> Bool {
        guard let seal = original.seal else { return false }
        let fonts = CloneBuilder.fontsFolder(in: draft)
        let names = ((try? files.contentsOfDirectory(atPath: fonts.path)) ?? []).map { "Resources/\(fonts.lastPathComponent)/\($0)" }
        let signed = original.signed.map(pathInContents)
        guard try seal.apply(to: draft, launcher: ClonePlist.bootstrapName, signed: signed, added: names + ["Resources/\(ClonePlist.artworkFilename)"]) else { return false }
        return LocalSignature.isIntact(draft, checking: kSecCSCheckAllArchitectures)
            && original.signed.allSatisfy { LocalSignature.isIntact($0, includingNestedCode: true) } && original.isIntact
    }

    func publish() throws -> URL {
        try verifyDestination()
        let replacing = previous.flatMap { ClonePlist.storedKey(of: $0) == request.profileKey ? $0 : nil }
        if let existing = replacing {
            if files.fileExists(atPath: rollback.path) { try files.removeItem(at: rollback) }
            try files.moveItem(at: existing, to: rollback)
        }
        do {
            try files.moveItem(at: draft, to: destination)
        } catch {
            if let existing = replacing { try? files.moveItem(at: rollback, to: existing) }
            throw error
        }
        if let existing = replacing {
            try? files.removeItem(at: rollback)
            if existing.lastPathComponent != destination.lastPathComponent { AppRegistry.forget([existing]) }
        }
        AppRegistry.add(destination)
        return destination
    }
}
