import Combine
import Foundation

@MainActor
public final class ReleaseMonitor: ObservableObject {
    public enum Status: Sendable, Equatable {
        case idle, current, checking, unreachable, throttled
    }

    public static let pollInterval: TimeInterval = 86_400
    static let retryInterval: TimeInterval = 3_600

    @Published public private(set) var lookupState = Status.idle
    @Published public private(set) var offer: PublishedRelease?
    @Published public var pollsForReleases: Bool {
        didSet {
            preferences.set(pollsForReleases, forKey: Self.enabledKey)
            if !pollsForReleases { offer = nil }
        }
    }

    static let checkedKey = "update.lastChecked"
    private static let enabledKey = "update.automaticChecks"
    private static let hiddenKey = "update.dismissedVersion"
    private let preferences: UserDefaults
    private let service: ReleaseProvider
    private let installed: String
    private let clock: () -> Date
    private var wasAsked = false

    public init(provider service: ReleaseProvider, installed: String, preferences storage: UserDefaults = .standard,
                clock: @escaping () -> Date = { Date() }) {
        self.service = service
        self.clock = clock
        self.installed = installed
        preferences = storage
        pollsForReleases = storage.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    public func hideOffer() {
        guard let shown = offer else { return }
        preferences.set(shown.version, forKey: Self.hiddenKey)
        offer = nil
    }

    public func pollWhenScheduled() async {
        guard pollsForReleases else { return }
        if let previous = preferences.object(forKey: Self.checkedKey) as? Date,
           (0..<Self.pollInterval).contains(clock().timeIntervalSince(previous)) { return }
        await loadPublication(manual: false)
    }

    public func requestLatestRelease() async { await loadPublication(manual: true) }

    private func loadPublication(manual: Bool) async {
        if manual { wasAsked = true }
        if lookupState == .checking { return }
        lookupState = .checking
        preferences.set(clock(), forKey: Self.checkedKey)
        defer { wasAsked = false }
        do {
            let latest = try await service.fetchPublication()
            let newer = ReleaseTag.supersedes(latest.version, installed: installed)
            let hidden = preferences.string(forKey: Self.hiddenKey) == latest.version
            let show = wasAsked || (pollsForReleases && !hidden)
            offer = newer && show ? latest : nil
            lookupState = newer ? .idle : .current
        } catch {
            let retry = clock().addingTimeInterval(Self.retryInterval)
            preferences.set(retry.addingTimeInterval(-Self.pollInterval), forKey: Self.checkedKey)
            lookupState = (error as? ReleaseLookupError) == .requestThrottled ? .throttled : .unreachable
        }
    }
}
