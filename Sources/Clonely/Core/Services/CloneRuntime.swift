import AppKit

public enum CloneRuntime {
    public static func liveProcesses(for item: Clone) -> [NSRunningApplication] {
        var candidates = NSRunningApplication.runningApplications(withBundleIdentifier: item.applicationID)
        if item.sourceID == DiscordLauncher.bundleID {
            candidates += discordClients(in: item.browserData)
        }
        return candidates.filter { process in !ProcessLifetime.didStop(process) }
    }

    public static func discordClients(in profile: URL) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: DiscordLauncher.bundleID).filter { process in
            guard let bundle = process.bundleURL else { return false }
            return DiscordLauncher.ownsClient(bundle, in: profile) && !ProcessLifetime.didStop(process)
        }
    }

    public static func reopenDiscord(_ client: NSRunningApplication, session: ElectronSession, timeout seconds: TimeInterval = 10) {
        guard let bundle = client.bundleURL else {
            client.activate(options: [.activateIgnoringOtherApps])
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = Array(session.commandLine(executable: bundle.path).dropFirst())
        configuration.environment = session.profileEnvironment(for: bundle) { _ in false }
        let finished = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: bundle, configuration: configuration) { _, _ in finished.signal() }
        _ = finished.wait(timeout: .now() + seconds)
    }

    public static func hasLiveProcess(_ item: Clone) -> Bool {
        liveProcesses(for: item).first != nil
    }

    public static func isInUse(profileKey key: String, userHome home: String) -> Bool {
        let identifier = ClonelyPlistKey.cloneNamespace + key
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        if running.contains(where: { !ProcessLifetime.didStop($0) }) { return true }
        if !discordClients(in: CloneData.browserFolder(profileKey: key, userHome: home)).isEmpty { return true }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: identifier).contains { owns($0, profileKey: key) }
    }

    static func owns(_ app: URL, profileKey key: String) -> Bool {
        Set(app.pathComponents).isDisjoint(with: [".Trash", ".Trashes"]) && ClonePlist.storedKey(of: app) == key
    }

    public static func stopProcesses(_ item: Clone, timeout seconds: TimeInterval = 8) async -> Bool {
        await ProcessLifetime.stop(liveProcesses(for: item), within: seconds)
    }
}
