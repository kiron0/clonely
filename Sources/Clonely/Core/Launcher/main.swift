import ClonelyKit
import AppKit

extension LaunchManifest {
    var sourceLocation: URL? {
        let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: sourceID)
        return LaunchPolicy.locateSource(registration: registered, savedPath: sourcePath, sourceID: sourceID,
                                           fileExists: FileManager.default.fileExists(atPath:))
    }
}

struct ProfileLock {
    let descriptor: Int32

    init?(file: URL) {
        descriptor = open(file.path, O_NOFOLLOW | O_RDWR | O_CREAT, 0o600)
        if descriptor < 0 { return nil }
    }

    func acquire(blocking: Bool) -> Bool {
        flock(descriptor, blocking ? LOCK_EX : LOCK_NB | LOCK_EX) == 0
    }

    func release() { close(descriptor) }
}

private struct CloneLaunch {
    private var location: URL
    private var settings: LaunchManifest
    private let source, profile: URL
    private let home: String
    private let sourceTitle: String
    private let installed: String?
    private var icon: String { location.appending(path: "Contents/Resources/\(ClonePlist.artworkFilename)").path }
    private var support: URL { profile.deletingLastPathComponent() }
    private var receipt: URL { support.appending(path: "downgrade-ack") }
    private var pair: String { LaunchPolicy.rollbackReceipt(savedRelease: settings.copiedRelease, installed: installed) }

    init(bundle: URL, home: String) {
        location = bundle
        self.home = home
        guard let values = LaunchManifest.read(at: bundle) else {
            Self.stop("This clone can’t be opened", "Some information is missing. Make this clone again in Clonely.", bundle)
        }
        settings = values
        let name = URL(fileURLWithPath: values.sourcePath).deletingPathExtension().lastPathComponent
        sourceTitle = name
        guard let resolved = values.sourceLocation else {
            Self.stop("\(values.name) needs \(name)", "Install \(name) again to open this clone. Your data is still here.", bundle)
        }
        source = resolved
        installed = ClonePlist.releaseLabel(ofBundleAt: resolved)
        profile = CloneData.browserFolder(profileKey: values.profileKey, userHome: home)
    }

    private static func stop(_ heading: String, _ detail: String, _ bundle: URL) -> Never {
        let picture = bundle.appending(path: "Contents/Resources/\(ClonePlist.artworkFilename)")
        let alert = LauncherDialog(title: heading, message: detail, primary: "OK", iconPath: picture.path)
        _ = alert.ask()
        exit(EXIT_FAILURE)
    }

    private var binary: URL {
        let filename = settings.sourceBinary ?? (try? SourceInspection.readSource(source).executable) ?? sourceTitle
        return location.appending(path: "Contents/MacOS").appending(component: filename)
    }

    private var decision: LaunchPolicy.StartupDecision {
        let difference = LaunchPolicy.compareReleases(savedRelease: settings.copiedRelease, installed: installed)
        let saved = try? String(contentsOf: receipt, encoding: .utf8)
        return LaunchPolicy.startupDecision(change: difference, missingExecutable: !FileManager.default.isExecutableFile(atPath: binary.path),
                                    consented: saved == pair)
    }

    private func shouldRefresh() -> Bool {
        let old = RefreshPrompt.conciseLabel(settings.copiedRelease ?? "a newer version")
        let new = RefreshPrompt.conciseLabel(installed ?? "an older version")
        switch decision {
        case .openCopy: return false
        case .recreateCopy: return true
        case .confirmRollback:
            let question = LauncherDialog(
                title: "\(sourceTitle) went back to an older version",
                message: "\(settings.name) uses \(old). Your Mac has \(new). You can open the clone as it is, or update \(sourceTitle) first.",
                primary: "Open", secondary: "Not now", iconPath: icon)
            switch question.ask() {
            case .secondary: exit(EXIT_SUCCESS)
            case .primary: try? pair.write(to: receipt, atomically: true, encoding: .utf8)
            case .unanswered: break
            }
            return false
        case .confirmOlderSource:
            let warning = LauncherDialog(
                title: "\(settings.name) needs to be made again",
                message: "Part of this clone is missing. \(sourceTitle) \(new) may be unable to read data saved with \(old). The safest choice is to update \(sourceTitle) first.",
                primary: "Not now", secondary: "Use the older version", iconPath: icon)
            if warning.ask() != .secondary { exit(EXIT_SUCCESS) }
            return true
        }
    }

    private mutating func rebuildIfNeeded() throws {
        guard let lock = ProfileLock(file: support.appending(path: "resync.lock")) else { throw CocoaError(.fileWriteNoPermission) }
        defer { lock.release() }
        guard lock.acquire(blocking: true) else { throw CocoaError(.fileLocking) }
        settings = LaunchManifest.read(at: location) ?? settings
        guard [.recreateCopy, .confirmOlderSource].contains(decision) else { return }
        let request = CloneSpec(name: settings.name, profileKey: settings.profileKey, originalApp: try SourceInspection.readSource(source))
        let resources = CloneBuilder.fontsFolder(in: location)
        let launcher = location.appending(path: "Contents/MacOS/\(ClonePlist.bootstrapName)")
        let builder = CloneBuilder(launcherTool: launcher, bootstrapRevision: settings.bootstrapRevision,
                                       fonts: resources, drawIcon: IconDrawing.readSourceImage)
        location = try builder.installCopy(request, artwork: .reuseArtwork, in: location.deletingLastPathComponent())
        settings = LaunchManifest.read(at: location) ?? settings
    }

    mutating func startProfile() -> Never {
        let repair = "Open Clonely, change the icon and save to rebuild this clone. Your data will stay in place."
        do {
            let discord = settings.sourceID == DiscordLauncher.bundleID
            let session = ElectronSession(sourceID: settings.sourceID, browserData: profile)
            if discord, let running = CloneRuntime.discordClients(in: profile).first {
                CloneRuntime.reopenDiscord(running, session: session)
                exit(EXIT_SUCCESS)
            }
            try CloneData.prepare(profile)
            if shouldRefresh() {
                do { try rebuildIfNeeded() } catch { PlainLanguage.record(error) }
            }
            let program = binary
            guard FileManager.default.isExecutableFile(atPath: program.path) else {
                Self.stop("\(settings.name) is incomplete", repair, location)
            }
            if program.lastPathComponent == ClonePlist.bootstrapName {
                Self.stop("Choose the original app", "Make this clone again from \(sourceTitle) in Clonely.", location)
            }
            let environment = session.profileEnvironment(for: source, fileExists: FileManager.default.fileExists(atPath:))
            for (variable, folder) in environment {
                try CloneData.createPrivateDirectory(at: URL(fileURLWithPath: folder))
                if setenv(variable, folder, 1) != 0 { throw CocoaError(.fileWriteUnknown) }
            }
            for (flag, value) in session.launchFlags(for: source, fileExists: FileManager.default.fileExists(atPath:)) {
                if setenv(flag, value, 1) != 0 { throw CocoaError(.fileWriteUnknown) }
            }
            try session.prepareFolders()
            let launcher = program.deletingLastPathComponent().appending(path: ClonePlist.bootstrapName)
            if !discord { WorkspaceAgent.spawnMonitor(at: launcher, userHome: home) }
            let command = session.commandLine(executable: program.path)
            let arguments = command.map { strdup($0) } + [nil]
            execv(program.path, arguments)
            Self.stop("\(settings.name) couldn’t be opened", repair, location)
        } catch {
            Self.stop("\(settings.name) couldn’t be opened", PlainLanguage.explain(error), location)
        }
    }
}

let invocation = CommandLine.arguments
switch invocation {
case _ where LauncherDialog.isInvocation(invocation): MainActor.assumeIsolated { LauncherDialog.serveRequest() }
case _ where IconDrawing.isInvocation(invocation): MainActor.assumeIsolated { IconDrawing.serveRequest() }
case _ where LinkOwnership.requestsWorkspaceAgent(invocation): WorkspaceAgent.serveRequest()
default:
    var launch = CloneLaunch(bundle: Bundle.main.bundleURL, home: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
    launch.startProfile()
}
