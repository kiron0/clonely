import ClonelyKit
import AppKit
import Combine

enum WorkspaceAgent {
    private static let worker = "--clonely-watch-workspace"

    static var helperEnvironment: [String: String] {
        var variables = ProcessInfo.processInfo.environment
        variables["__CFBundleIdentifier"] = nil
        variables["XPC_SERVICE_NAME"] = nil
        return variables
    }

    private static func child(at executable: URL, arguments: [String]) throws -> Process {
        let child = Process()
        child.executableURL = executable
        child.environment = helperEnvironment
        child.arguments = arguments
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        try child.run()
        return child
    }

    static func spawnMonitor(at executable: URL, userHome home: String) {
        guard !hasCurrentMonitor(LinkOwnership.leaseFile(userHome: home)) else { return }
        try? child(at: executable, arguments: [LinkOwnership.invocationFlag]).waitUntilExit()
    }

    private static func hasCurrentMonitor(_ file: URL) -> Bool {
        guard let lease = ProfileLock(file: file) else { return false }
        defer { lease.release() }
        guard !lease.acquire(blocking: false), let record = try? String(contentsOf: file, encoding: .utf8) else { return false }
        return record.contains(" ") && LinkOwnership.supersededProcess(leaseRecord: record) == nil
    }

    static func serveRequest() -> Never {
        if !CommandLine.arguments.contains(worker) {
            let executable = URL(fileURLWithPath: CommandLine.arguments[0])
            _ = try? child(at: executable, arguments: [LinkOwnership.invocationFlag, worker])
            exit(EXIT_SUCCESS)
        }
        _ = setsid()
        let location = LinkOwnership.leaseFile(userHome: helperEnvironment["HOME"] ?? NSHomeDirectory())
        do {
            try CloneData.createPrivateDirectory(at: location.deletingLastPathComponent())
            guard let lease = ProfileLock(file: location), becomeOwner(lease, location) else { exit(EXIT_SUCCESS) }
            let stream = FileHandle(fileDescriptor: lease.descriptor, closeOnDealloc: false)
            try stream.truncate(atOffset: 0)
            try stream.write(contentsOf: Data(LinkOwnership.leaseRecord(pid: getpid()).utf8))
            let monitor = WorkspaceMonitor()
            withExtendedLifetime(monitor) { RunLoop.main.run() }
        } catch {
            PlainLanguage.record(error)
        }
        exit(EXIT_SUCCESS)
    }

    private static func becomeOwner(_ lease: ProfileLock, _ file: URL) -> Bool {
        if lease.acquire(blocking: false) { return true }
        guard let record = try? String(contentsOf: file, encoding: .utf8),
              let retired = LinkOwnership.supersededProcess(leaseRecord: record),
              kill(retired, SIGTERM) == 0 else { return false }
        let until = ContinuousClock.now.advanced(by: .seconds(2))
        repeat {
            Thread.sleep(forTimeInterval: 0.1)
            if lease.acquire(blocking: false) { return true }
        } while ContinuousClock.now < until
        return false
    }
}

private final class WorkspaceMonitor {
    private var subscriptions = Set<AnyCancellable>()
    private var focused = [String: (owner: LinkOwner, process: NSRunningApplication)]()
    private var claimed = Set<String>()
    private var prompted = [String: Date]()
    private var dialogs = Set<String>()
    private var reopening = 0
    private var closing = false
    private let system = NSWorkspace.shared

    init() {
        let events = system.notificationCenter
        events.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .compactMap { $0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.activated($0) }
            .store(in: &subscriptions)
        for seconds in [3, 10] {
            events.publisher(for: NSWorkspace.didLaunchApplicationNotification)
                .delay(for: .seconds(seconds), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in self?.restoreFocus() }
                .store(in: &subscriptions)
        }
        let terminations = events.publisher(for: NSWorkspace.didTerminateApplicationNotification).map { _ in () }
        Timer.publish(every: 30, tolerance: 10, on: .main, in: .common).autoconnect().map { _ in () }
            .merge(with: terminations)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.finishIfIdle() }
            .store(in: &subscriptions)
        if let current = system.frontmostApplication { activated(current) }
    }

    private func activated(_ process: NSRunningApplication) {
        guard !closing, let path = process.bundleURL else { return }
        if let candidate = LinkOwner(handlerLocation: path), !candidate.linkSchemes.isEmpty {
            let common = LinkOwnership.familySchemes(of: candidate, handlers: SchemeRegistry.candidates)
            if !common.isEmpty {
                focused[candidate.sourceFamily] = (candidate, process)
                route(common, to: candidate)
            }
        }
        if process.bundleIdentifier?.hasPrefix(ClonelyPlistKey.cloneNamespace) == true {
            offerUpdate(process, path)
        }
    }

    private func restoreFocus() {
        focused = focused.filter { !ProcessLifetime.didStop($0.value.process) }
        for entry in focused.values {
            route(LinkOwnership.familySchemes(of: entry.owner, handlers: SchemeRegistry.candidates), to: entry.owner)
        }
    }

    private func route(_ links: [String], to app: LinkOwner) {
        guard !closing, SharedPreferences.isOn(SharedPreferences.routesLinks) else { return }
        let file = app.handlerLocation
        let changes = LinkOwnership.pendingRegistrations(activated: app, shared: links, currentDefault: SchemeRegistry.registeredApp)
        for link in changes {
            claimed.insert(link)
            SchemeRegistry.registerApp(sourceURL: file, forScheme: link, completion: { _ in })
        }
    }

    private func offerUpdate(_ process: NSRunningApplication, _ file: URL) {
        guard SharedPreferences.isOn(SharedPreferences.suggestsRelaunch),
              let item = LaunchManifest.read(at: file), !dialogs.contains(item.profileKey),
              let before = item.copiedRelease, let source = item.sourceLocation,
              let after = ClonePlist.releaseLabel(ofBundleAt: source) else { return }
        let key = item.profileKey
        let timestamp = Date()
        guard RefreshPrompt.shouldOfferRefresh(savedRelease: before, installed: after, lastShown: prompted[key], now: timestamp) else { return }
        prompted[key] = timestamp
        dialogs.insert(key)
        let bundle = Bundle(url: source)
        let label = ["CFBundleDisplayName", "CFBundleName"].compactMap { bundle?.object(forInfoDictionaryKey: $0) as? String }.first
        let copy = RefreshPrompt.dialogCopy(cloneName: item.name, sourceTitle: label ?? source.deletingPathExtension().lastPathComponent,
                                       sourceID: item.sourceID, savedRelease: before, installed: after)
        let prompt = LauncherDialog(title: copy.title, message: copy.message, primary: "Relaunch now", secondary: "Later",
                                    iconPath: file.appending(path: "Contents/Resources/\(ClonePlist.artworkFilename)").path, timeout: 120)
        Task { @MainActor in
            let response = await Task.detached(priority: .userInitiated) { prompt.ask() }.value
            dialogs.remove(key)
            if response == .unanswered { prompted.removeValue(forKey: key) }
            if response == .primary {
                reopening += 1
                ProcessLifetime.reopenAfterExit(process, at: file) { _ in self.reopening -= 1 }
            }
        }
    }

    private func finishIfIdle() {
        guard !closing, reopening == 0 else { return }
        let running = system.runningApplications.filter { $0.processIdentifier != getpid() && !ProcessLifetime.didStop($0) }
        let identifiers = Set(running.compactMap(\.bundleIdentifier))
        if identifiers.contains(where: { $0.hasPrefix(ClonelyPlistKey.cloneNamespace) }) { return }
        closing = true
        let restore = LinkOwnership.restorationTargets(linkSchemes: Array(claimed), currentDefault: {
            SchemeRegistry.registeredApp(forScheme: $0).flatMap(LinkOwner.init(handlerLocation:))
        }, processIsActive: identifiers.contains, originalURL: system.urlForApplication(withBundleIdentifier:))
        let pending = DispatchGroup()
        for (link, source) in restore {
            pending.enter()
            SchemeRegistry.registerApp(sourceURL: source, forScheme: link) { _ in pending.leave() }
        }
        pending.notify(queue: .main) { exit(EXIT_SUCCESS) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(EXIT_SUCCESS) }
    }
}
