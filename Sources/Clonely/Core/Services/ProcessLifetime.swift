import AppKit

public enum ProcessLifetime {
    public static func didStop(_ process: NSRunningApplication) -> Bool {
        Self.didStop(pid: process.processIdentifier, isTerminated: process.isTerminated)
    }

    static func didStop(pid identifier: pid_t, isTerminated reported: Bool) -> Bool {
        guard !reported, identifier > 0 else { return reported }
        if kill(identifier, 0) == 0 { return false }
        return errno == ESRCH
    }

    static func stop(_ processes: [NSRunningApplication], within seconds: TimeInterval) async -> Bool {
        let limit = ContinuousClock.now.advanced(by: .seconds(seconds))
        processes.forEach { _ = $0.terminate() }
        while processes.contains(where: { !didStop($0) }) {
            guard ContinuousClock.now < limit, !Task.isCancelled else { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }

    public static func reopenAfterExit(_ process: NSRunningApplication, at location: URL, timeout seconds: TimeInterval = 120,
                                completion finished: @escaping (Bool) -> Void) {
        Task { @MainActor in
            guard await stop([process], within: seconds) else { return finished(false) }
            do {
                try await Task.sleep(for: .seconds(1))
                _ = try await NSWorkspace.shared.openApplication(at: location, configuration: .init())
                finished(true)
            } catch {
                finished(false)
            }
        }
    }
}
