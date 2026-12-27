import AppKit
import ClonelyKit

@MainActor
final class RunningMonitor {
    private let onChange: @MainActor () -> Void
    private var exits: [pid_t: DispatchSourceProcess] = [:]

    init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let id = app?.bundleIdentifier,
                      id.hasPrefix(ClonelyPlistKey.cloneNamespace) || id == DiscordLauncher.bundleID else { return }
                MainActor.assumeIsolated { onChange() }
            }
        }
    }

    func watchExits(of processes: Set<pid_t>) {
        for (pid, source) in exits where !processes.contains(pid) {
            source.cancel()
            exits[pid] = nil
        }
        for pid in processes where exits[pid] == nil {
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.scheduleUpdate() }
            }
            source.resume()
            exits[pid] = source
        }
    }

    private func scheduleUpdate() {
        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            onChange()
        }
    }
}
