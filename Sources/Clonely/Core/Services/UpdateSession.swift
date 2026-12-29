import Combine
import Foundation

@MainActor
public final class UpdateSession: ObservableObject {
    public enum Phase: Equatable, Sendable {
        case idle, checking, ready, restarting
        case downloading(DownloadProgress)
        case failed(UpdateProblem)
    }

    @Published public private(set) var phase = Phase.idle
    @Published public private(set) var release: PublishedRelease?
    @Published public private(set) var notes: [ChangelogEntry] = []
    public private(set) var isInBackground = false
    private let installer: UpdateInstaller
    private var work: Task<Void, Never>?
    private var staged: URL?
    private var sample: (time: Date, received: Int64)?

    public init(installer: UpdateInstaller) { self.installer = installer }

    public var isLoading: Bool {
        switch phase {
        case .downloading, .checking: return true
        case .idle, .ready, .restarting, .failed: return false
        }
    }

    public func isReady(for update: PublishedRelease) -> Bool { phase == .ready && release == update }

    public func loadNotes(for update: PublishedRelease, newerThan installed: String) async {
        let entries = (try? await installer.fetchNotes(of: update)) ?? []
        guard !Task.isCancelled else { return }
        notes = entries.filter {
            ReleaseTag.supersedes($0.version, installed: installed) && !ReleaseTag.supersedes($0.version, installed: update.version)
        }
    }

    public func start(_ update: PublishedRelease, inBackground: Bool = false) {
        guard phase != .restarting else { return }
        if release == update {
            if !inBackground { isInBackground = false }
            if isLoading || phase == .ready { return }
        }
        cancel()
        release = update
        isInBackground = inBackground
        phase = .downloading(DownloadProgress())
        let previous = work
        work = Task {
            await previous?.value
            await prepare(update)
        }
    }

    public func cancel() {
        guard phase != .restarting else { return }
        work?.cancel()
        phase = .idle
        sample = nil
        if staged != nil { installer.removeAbandonedWork() }
        staged = nil
    }

    public func leave() {
        switch phase {
        case .ready, .restarting: return
        case .downloading, .checking: if !isInBackground { cancel() }
        case .idle, .failed: cancel()
        }
    }

    public func install(whenIdle waitUntilIdle: @escaping @MainActor () async -> Void, quit: @escaping @MainActor () -> Void) {
        guard phase == .ready, let staged, let release else { return }
        phase = .restarting
        Task {
            await waitUntilIdle()
            do {
                try await installer.inspectAgain(staged, version: release.version)
                try installer.handOver(staged)
            } catch {
                self.staged = nil
                installer.removeAbandonedWork()
                phase = .failed(error as? UpdateProblem ?? .installerFailed)
                return
            }
            quit()
        }
    }

    private func prepare(_ update: PublishedRelease) async {
        guard !Task.isCancelled else { return }
        installer.removeAbandonedWork()
        do {
            let workspace = try installer.makeWorkspace()
            let archive = try await installer.download(update, to: workspace) { received, total in
                Task { @MainActor in self.advance(update, received: received, total: total) }
            }
            try Task.checkCancellation()
            phase = .checking
            let app = try await installer.unpack(archive, of: update, in: workspace)
            try Task.checkCancellation()
            staged = app
            phase = .ready
        } catch {
            installer.removeAbandonedWork()
            if !Task.isCancelled { phase = .failed(Self.problem(from: error)) }
        }
    }

    private func advance(_ update: PublishedRelease, received: Int64, total: Int64) {
        guard release == update, case .downloading(var shown) = phase, received > shown.received else { return }
        let now = Date()
        if let last = sample {
            let elapsed = now.timeIntervalSince(last.time)
            if elapsed >= 0.3 {
                shown.bytesPerSecond = Int64(Double(received - last.received) / elapsed)
                sample = (now, received)
            }
        } else {
            sample = (now, received)
        }
        (shown.received, shown.total) = (received, max(0, total))
        phase = .downloading(shown)
    }

    private static func problem(from error: Error) -> UpdateProblem {
        if let problem = error as? UpdateProblem { return problem }
        return error is URLError ? .downloadFailed : .unpackingFailed
    }
}
