import AppKit
import SwiftUI
import ClonelyKit

struct Notice: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
    var iconPath: String?
}

struct Confirmation: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let button: String
    let action: () -> Void
}

struct TransferRequest: Identifiable {
    enum Kind {
        case duplicate(Clone)
        case backUp(Clone)
        case restore(URL)
    }

    let id = UUID()
    let kind: Kind
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, appearance, clones, notifications, privacy, about

    var id: Self { self }
}

enum Page: Hashable {
    case overview
    case library(SidebarFilter)
    case clone(String)
    case settings(SettingsTab)
}

@MainActor
final class MainViewModel: ObservableObject {
    static let shared = MainViewModel()

    @Published var clones: [Clone] = []
    @Published private(set) var storageBytes = [String: Int64]()
    @Published private(set) var notices: [Notice] = []
    @Published private(set) var page: Page = .overview
    @Published private(set) var installedApps: [AppSupport] = []
    @Published private(set) var hasSurveyedApps = false
    @Published private(set) var damaged: Set<String> = []
    @Published private(set) var leftovers: [URL] = []
    @Published private(set) var leftoverSize: Int64 = 0
    @Published private(set) var unclaimedData: [URL] = []
    @Published var confirmation: Confirmation?
    @Published var transfer: TransferRequest?
    @Published var newCloneRequest: NewCloneRequest?
    @Published var removalCandidate: Clone?
    @Published var showsUpdateCheck = false
    @Published private(set) var running: Set<String> = []
    @Published private(set) var savedEdits = 0
    @Published private(set) var versionChanges: [String: LaunchPolicy.SourceDelta] = [:]
    @Published private var activeOperations = 0
    var isProcessing: Bool { activeOperations != 0 }
    @Published var deferredOperation: PendingOperation?

    enum PendingOperation {
        case reviseProfile(CloneEdit)
        case removeProfile(Clone)
        case duplicate(Clone)
        case backUp(Clone)
        var clone: Clone {
            switch self {
            case .reviseProfile(let edit): return edit.clone
            case .removeProfile(let i), .duplicate(let i), .backUp(let i): return i
            }
        }
    }

    @Published var presentedRelease: ChangelogEntry?
    @Published private var pausedProfiles = [String]()

    private var runningMonitor: RunningMonitor?
    private var sizeTask: Task<Void, Never>?
    private var sizesMeasured = Date.distantPast
    private var unmeasured: Set<String> = []
    private var verified: [URL: Date] = [:]
    private var healthTask: Task<Void, Never>?
    private var checked: [URL: Date] = [:]
    private var appsLoaded = Date.distantPast

    init() {
        CloneStore.recoverInterruptedBuilds(in: installFolder)
        CloneTransfer.removeAbandonedWork(in: dataFolder)
        presentedRelease = Changelog.consumeUnreadRelease(
            current: ClonelyConfig.releaseNumber,
            hasClones: !CloneStore.discoverProfiles(installFolder: installFolder, userHome: userHome).isEmpty)
        runningMonitor = RunningMonitor { [weak self] in self?.updateRunning() }
        reloadLibrary()
    }

    var canShowChangelog: Bool { Changelog.entry(for: ClonelyConfig.releaseNumber) != nil }

    func presentChangelog() { presentedRelease = Changelog.entry(for: ClonelyConfig.releaseNumber) }

    var cloneUpdateStatus: CloneUpdateStatus? {
        guard presentedRelease != nil, phase != .initial, !clones.isEmpty else { return nil }
        if phase == .working { return .refreshing }
        if !pausedProfiles.isEmpty { return .awaitingClosure(pausedProfiles) }
        return failedRevisions.isEmpty ? .finished : .incomplete
    }

    var needsKeychainAdvice: Bool {
        clones.map(\.sourceID).contains(where: RefreshPrompt.expectsKeychainPrompt)
    }

    var selectedClone: Clone? {
        guard case .clone(let profileKey) = page else { return nil }
        return clones.first { $0.profileKey == profileKey }
    }

    private(set) var returnPage: Page = .overview

    var showsWelcome: Bool {
        if case .settings = page { return false }
        return clones.isEmpty
    }

    var hasDialog: Bool {
        !notices.isEmpty || presentedRelease != nil || newCloneRequest != nil || removalCandidate != nil || deferredOperation != nil || confirmation != nil || transfer != nil || showsUpdateCheck
    }

    func dismissNotice() {
        if !notices.isEmpty { notices.removeFirst() }
    }

    func present(_ title: String, _ message: String, about clone: Clone? = nil) {
        let notice = Notice(title: title, message: message, iconPath: clone?.installedBundle.path)
        guard !notices.contains(where: { $0.title == title && $0.message == message }) else { return }
        notices.append(notice)
    }

    func open(_ destination: Page) {
        switch (page, destination) {
        case (.overview, _), (.library, _): returnPage = page
        default: break
        }
        page = destination
    }

    func goBack() { page = returnPage }

    func loadSupportedApps() async {
        guard Date().timeIntervalSince(appsLoaded) > 30 else { return }
        appsLoaded = Date()
        installedApps = await Task.detached(priority: .utility) {
            InstalledApps.survey(in: InstalledApps.defaultDirectories())
        }.value
        hasSurveyedApps = true
    }

    var supportedApps: [URL] { installedApps.filter(\.isSupported).map(\.url) }

    func visibleClones(in filter: SidebarFilter, matching query: String) -> [Clone] {
        clones.filter {
            filter.includes($0, running: running)
                && CloneFilter.includesQuery(name: $0.name, sourcePath: $0.sourcePath, query: query)
        }
    }

    let installFolder = CloneBuilder.preferredApplicationsFolder()
    private let userHome = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
    private var applicationNames: [String] = []
    private enum RefreshPhase { case initial, working, complete }
    private var phase = RefreshPhase.initial
    private var failedRevisions = Set<String>()
    private var notifiedProfiles = Set<String>()
    private lazy var bundledRevision: String? = Self.locateBootstrap() == nil ? nil : LauncherRevision.current

    func reloadLibrary(rebuilt: String? = nil) {
        clones = CloneStore.discoverProfiles(installFolder: installFolder, userHome: userHome)
        if let rebuilt { trustNewBuild(of: rebuilt) }
        applicationNames = readApplicationNames()
        AppIconStore.shared.indexProfiles(clones)
        versionChanges = sourceDeltas()
        returnPage = existing(returnPage)
        page = existing(page)
        updateRunning()
        measureDataSizes()
        checkHealth()
        let revision = pendingLauncherWork()
        pausedProfiles = revision.deferredProfiles.map(\.name)
        let pending = revision.deferredProfiles.map(\.profileKey).contains { !notifiedProfiles.contains($0) }
        if pending || !revision.readyProfiles.isEmpty {
            Task { await self.refreshBootstraps() }
        }
    }

    private func existing(_ page: Page) -> Page {
        switch page {
        case .clone(let profileKey) where !clones.contains(where: { $0.profileKey == profileKey }):
            return returnPage
        case .library(.app(let applicationID)) where !clones.contains(where: { $0.sourceID == applicationID }):
            return .library(.all)
        default:
            return page
        }
    }

    private func measureDataSizes(of changed: Set<String> = []) {
        let known = Set(clones.map(\.profileKey))
        if storageBytes.keys.contains(where: { !known.contains($0) }) { storageBytes = storageBytes.filter { known.contains($0.key) } }
        unmeasured.formUnion(changed)
        unmeasured.formUnion(clones.map(\.profileKey).filter { storageBytes[$0] == nil })
        if Date().timeIntervalSince(sizesMeasured) > 120 {
            unmeasured.formUnion(clones.map(\.profileKey))
            sizesMeasured = Date()
        }
        let measured = clones.filter { unmeasured.contains($0.profileKey) }
        guard sizeTask == nil, !measured.isEmpty else { return }
        unmeasured = []
        sizeTask = Task {
            let sizes = await CloneStore.allocatedBytes(of: measured)
            sizeTask = nil
            storageBytes.merge(sizes) { _, new in new }
            measureDataSizes()
        }
    }

    private func checkHealth() {
        guard healthTask == nil else { return }
        let candidates = clones.filter { checked[$0.installedBundle] != Self.lastChange(of: $0.installedBundle) }
        guard !candidates.isEmpty else { return }
        healthTask = Task {
            for clone in candidates { _ = await isHealthy(clone) }
            healthTask = nil
        }
    }

    private func isHealthy(_ clone: Clone, verifyNow: Bool = false) async -> Bool {
        let url = clone.installedBundle
        let change = Self.lastChange(of: url)
        if verifyNow || checked[url] != change {
            let isIntact = await Task.detached(priority: .userInitiated) { LocalSignature.isIntact(url) }.value
            checked[url] = change
            verified[url] = isIntact ? Date() : nil
            if isIntact { damaged.remove(clone.profileKey) } else { damaged.insert(clone.profileKey) }
        }
        return !damaged.contains(clone.profileKey)
    }

    private static let trustedSeconds: TimeInterval = 600

    private func trustNewBuild(of profileKey: String) {
        guard let clone = clones.first(where: { $0.profileKey == profileKey }) else { return }
        checked[clone.installedBundle] = Self.lastChange(of: clone.installedBundle)
        verified[clone.installedBundle] = Date()
        damaged.remove(profileKey)
    }

    private static func lastChange(of bundle: URL) -> Date {
        let plist = bundle.appendingPathComponent("Contents/_CodeSignature/CodeResources")
        return (try? FileManager.default.attributesOfItem(atPath: plist.path))?[.modificationDate] as? Date ?? .distantPast
    }

    func checkEveryClone() async -> String {
        guard !clones.isEmpty else { return "You have no clones to check." }
        var broken: [String] = []
        for clone in clones where !running.contains(clone.profileKey) {
            let url = clone.installedBundle
            let isIntact = await Task.detached(priority: .userInitiated) {
                LocalSignature.isIntact(url, includingNestedCode: true)
            }.value
            checked[url] = Self.lastChange(of: url)
            if isIntact { damaged.remove(clone.profileKey) } else { damaged.insert(clone.profileKey); broken.append(clone.name) }
        }
        let skipped = running.count
        let suffix = skipped == 0 ? "" : skipped == 1 ? " The open one was skipped." : " The \(skipped) open ones were skipped."
        if broken.isEmpty { return "Everything checked is fine.\(suffix)" }
        return "\(Changelog.joinedTitles(broken)) \(broken.count == 1 ? "needs" : "need") repair. Open \(broken.count == 1 ? "it" : "them") from Clonely to fix \(broken.count == 1 ? "it" : "them").\(suffix)"
    }

    func isIconOutdated(_ clone: Clone) -> Bool {
        guard case .marked = clone.icon, let style = clone.iconStyle else { return false }
        return style != IconStyle.current
    }

    func redrawIcons(of chosen: [Clone]) async -> String {
        let markedProfiles = chosen.filter { if case .marked = $0.icon { return true } else { return false } }
        guard !markedProfiles.isEmpty else { return "No clone has a badge. Other icons follow your Mac by themselves." }
        let ready = markedProfiles.filter { !CloneRuntime.hasLiveProcess($0) }
        var failed: [String] = []
        for clone in ready {
            guard let app = sourceLocation(for: clone),
                  await saveProfile(name: clone.name, sourceURL: app, icon: .reuseArtwork, replacingKey: clone.profileKey) == nil
            else { failed.append(clone.name); continue }
        }
        let waiting = markedProfiles.count - ready.count
        var parts = [failed.isEmpty ? "The badges are up to date." : "\(Changelog.joinedTitles(failed)) couldn\u{2019}t be redrawn."]
        if waiting > 0 { parts.append(waiting == 1 ? "Quit the open one and try again to include it." : "Quit the \(waiting) open ones and try again to include them.") }
        return parts.joined(separator: " ")
    }

    func measureLeftovers() async {
        let known = clones
        let home = userHome
        let found = await Task.detached(priority: .utility) { () -> (Leftovers, Int64) in
            let data = Leftovers.find(userHome: home, clones: known) { CloneRuntime.isInUse(profileKey: $0, userHome: home) }
            return (data, data.deletable.reduce(0) { $0 + CloneStore.size(ofFolder: $1) })
        }.value
        leftovers = found.0.deletable
        unclaimedData = found.0.unclaimed
        leftoverSize = found.1
    }

    func revealUnclaimedData() { NSWorkspace.shared.activateFileViewerSelecting(unclaimedData) }

    func discardLeftovers() {
        let library = CloneStore.discoverProfiles(installFolder: installFolder, userHome: userHome)
        let current = Set(Leftovers.find(userHome: userHome, clones: library) {
            CloneRuntime.isInUse(profileKey: $0, userHome: userHome)
        }.deletable)
        do {
            for folder in leftovers where current.contains(folder) {
                try FileManager.default.trashItem(at: folder, resultingItemURL: nil)
            }
        } catch {
            present("Some data wasn\u{2019}t moved", PlainLanguage.explain(error, otherwise: CloneStoreError.trashFailed("").explanation))
        }
        Task { await measureLeftovers() }
    }

    var dataFolder: URL {
        CloneData.profileRoot(userHome)
    }

    func revealDataFolder() {
        try? CloneData.createPrivateDirectory(at: dataFolder)
        NSWorkspace.shared.activateFileViewerSelecting([dataFolder])
    }

    private func repair(_ clone: Clone) async -> Bool {
        let title = "\(clone.name) couldn\u{2019}t be repaired"
        guard let sourceURL = sourceLocation(for: clone) else {
            present(title, OriginalAppError.missing(clone.sourceTitle).explanation, about: clone)
            return false
        }
        if let problem = await saveProfile(name: clone.name, sourceURL: sourceURL, icon: .reuseArtwork, replacingKey: clone.profileKey) {
            present(title, "\(problem)\n\nIts data is safe.", about: clone)
            return false
        }
        return true
    }

    private func updateRunning() {
        var slugs: Set<String> = []
        var processes: Set<pid_t> = []
        for clone in clones {
            let apps = CloneRuntime.liveProcesses(for: clone)
            guard !apps.isEmpty else { continue }
            slugs.insert(clone.profileKey)
            processes.formUnion(apps.map(\.processIdentifier))
        }
        if slugs != running {
            let changed = slugs.symmetricDifference(running)
            running = slugs
            measureDataSizes(of: changed)
        }
        runningMonitor?.watchExits(of: processes)
    }

    private func pendingLauncherWork() -> LauncherBatch {
        .schedule(clones: clones, installedRevision: bundledRevision, excluding: failedRevisions) {
            CloneRuntime.hasLiveProcess($0)
        }
    }

    private static func locateBootstrap() -> URL? {
        let binary = ClonePlist.bootstrapName
        let development = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: binary)
        let shipped = Bundle.main.url(forResource: binary, withExtension: nil)
        return [shipped, development].compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private func sourceLocation(for item: Clone) -> URL? {
        let known = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.sourceID)
        return LaunchPolicy.locateSource(registration: known, savedPath: item.sourcePath, sourceID: item.sourceID,
                                         fileExists: FileManager.default.fileExists(atPath:))
    }

    private func sourceDeltas() -> [String: LaunchPolicy.SourceDelta] {
        let families = Dictionary(grouping: clones) { [$0.sourceID, $0.sourcePath] }.values
        return families.reduce(into: [:]) { deltas, family in
            let installed = sourceLocation(for: family[0]).flatMap(ClonePlist.releaseLabel(ofBundleAt:))
            for clone in family { deltas[clone.profileKey] = LaunchPolicy.compareReleases(savedRelease: clone.copiedRelease, installed: installed) }
        }
    }

    func shouldRecreate(_ clone: Clone) -> Bool { versionChanges[clone.profileKey]?.requiresRefresh == true }

    func hasOlderSource(_ clone: Clone) -> Bool { versionChanges[clone.profileKey] == .sourceOlder }

    private func assembleProfile(spec: CloneSpec, icon: ArtworkChoice, launcher: URL, replacing clone: Clone?) async throws {
        let generator = CloneBuilder(
            launcherTool: launcher, fonts: Bundle.main.resourceURL?.appendingPathComponent("Fonts"))
        try await Task.detached(priority: .userInitiated) { [folder = installFolder, home = userHome] in
            let carried = try clone.flatMap { try ClaudeCode.carryOver(to: $0, userHome: home) }
            do {
                _ = try generator.installCopy(spec, artwork: icon, in: folder) {
                    clone.map { !CloneRuntime.hasLiveProcess($0) } ?? true
                }
            } catch {
                if let carried { try? FileManager.default.removeItem(at: carried) }
                throw error
            }
        }.value
    }

    func keptData() -> [KeptData] { KeptData.available(userHome: userHome, clones: clones) }

    func saveProfile(name: String, sourceURL: URL, icon: ArtworkChoice, replacingKey: String? = nil,
                     reusing kept: KeptData? = nil) async -> String? {
        let existing = clones.first { $0.profileKey == replacingKey }
        if let existing, CloneRuntime.hasLiveProcess(existing) { return "Quit \(existing.name) first, then try again." }
        guard !isProcessing else { return Self.busyMessage }
        if let problem = CloneName.problem(with: name) { return problem }
        activeOperations += 1
        defer { activeOperations -= 1 }
        do {
            guard let launcher = Self.locateBootstrap() else { throw ClonelyInstallError.damaged }
            let reusable = kept.flatMap { keptData().contains($0) ? $0 : nil }
            let profileKey = replacingKey ?? reusable?.profileKey
                ?? ProfileKey.allocate(for: name, clones: clones, userHome: userHome)
            let spec = CloneSpec(name: name, profileKey: profileKey, originalApp: try SourceInspection.readSource(sourceURL))
            try await assembleProfile(spec: spec, icon: icon, launcher: launcher, replacing: existing)
            reusable?.markReused(userHome: userHome)
            reloadLibrary(rebuilt: profileKey)
            if replacingKey == nil {
                open(.clone(profileKey))
                if ConfigStore.shared.opensAfterCreating, let created = clones.first(where: { $0.profileKey == profileKey }) { openProfile(created) }
            }
            return nil
        } catch {
            return PlainLanguage.explain(error)
        }
    }

    private static let busyMessage = "Clonely is still working on another clone. Try again in a moment."

    private var takenNames: [String] { clones.map(\.name) + applicationNames }

    private func readApplicationNames() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: installFolder.path)) ?? [])
            .filter { $0.hasSuffix(".app") && !$0.hasPrefix(".") }.map { String($0.dropLast(4)) }
    }

    func problem(withName name: String, current: String? = nil) -> String? {
        if let problem = CloneName.problem(with: name) { return problem }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard trimmed.caseInsensitiveCompare(current ?? "") != .orderedSame,
              CloneNaming.isTaken(trimmed, by: takenNames) else { return nil }
        return "Your Applications folder already has an app called \(trimmed). Choose another name."
    }

    func suggestedCopyName(for clone: Clone) -> String {
        CloneNaming.available("\(clone.name) copy", existing: takenNames)
    }

    private func generator() throws -> CloneBuilder {
        guard let launcher = Self.locateBootstrap() else { throw ClonelyInstallError.damaged }
        return CloneBuilder(launcherTool: launcher, fonts: Bundle.main.resourceURL?.appendingPathComponent("Fonts"))
    }

    func duplicate(_ clone: Clone, name: String) async -> String? {
        guard !isProcessing else { return Self.busyMessage }
        if let problem = CloneName.problem(with: name) { return problem }
        activeOperations += 1
        defer { activeOperations -= 1 }
        do {
            guard let sourceURL = sourceLocation(for: clone) else { throw OriginalAppError.missing(clone.sourceTitle) }
            let profileKey = ProfileKey.allocate(for: name, clones: clones, userHome: userHome)
            let spec = CloneSpec(name: name, profileKey: profileKey, originalApp: try SourceInspection.readSource(sourceURL))
            let generator = try generator()
            let (root, output) = (dataFolder.appendingPathComponent(profileKey), installFolder)
            try await Task.detached(priority: .userInitiated) {
                try Self.install(data: clone.browserData.deletingLastPathComponent(), at: root, sourceID: clone.sourceID,
                                 formerFolder: clone.browserData.deletingLastPathComponent().path) {
                    guard !CloneRuntime.hasLiveProcess(clone) else { throw CloneTransferError.openedMeanwhile(clone.name) }
                    _ = try generator.installCopy(spec, artwork: CloneTransfer.icon(of: clone), in: output)
                }
            }.value
            finishAdding(profileKey)
            return nil
        } catch {
            return PlainLanguage.explain(error)
        }
    }

    enum BackupResult: Equatable {
        case saved(passwordIsInKeychain: Bool)
        case backupError(String)
    }

    func backUp(_ clone: Clone, password: String, to file: URL, savingPassword: Bool) async -> BackupResult {
        guard !isProcessing else { return .backupError(Self.busyMessage) }
        activeOperations += 1
        defer { activeOperations -= 1 }
        let work = dataFolder
        do {
            let isInKeychain = try await Task.detached(priority: .userInitiated) {
                let identifier = try CloneBackup.write(clone, password: password, to: file, workRoot: work) {
                    !CloneRuntime.hasLiveProcess(clone)
                }
                guard savingPassword else { return false }
                do {
                    try BackupKeychain().save(password, for: identifier, cloneName: clone.name, fileName: file.lastPathComponent)
                    return true
                } catch {
                    PlainLanguage.record(error)
                    return false
                }
            }.value
            return .saved(passwordIsInKeychain: isInKeychain)
        } catch {
            return .backupError(PlainLanguage.explain(error, otherwise: "The backup couldn\u{2019}t be saved there. Choose another folder, then try again."))
        }
    }

    func restore(_ file: URL, password: String) async -> String? {
        guard !isProcessing else { return Self.busyMessage }
        activeOperations += 1
        defer { activeOperations -= 1 }
        do {
            let generator = try generator()
            let (work, output, names) = (dataFolder, installFolder, takenNames)
            let known = clones.map { URL(fileURLWithPath: $0.sourcePath) }
            let (existing, home) = (clones, userHome)
            let profileKey = try await Task.detached(priority: .userInitiated) {
                try CloneTransfer.withWorkFolder(in: work) { folder in
                    let backup = try CloneBackup.open(file, password: password, in: folder)
                    let manifest = backup.manifest
                    let registered = [NSWorkspace.shared.urlForApplication(withBundleIdentifier: manifest.appBundleID)].compactMap { $0 }
                    let installed = InstalledApps.supported(in: InstalledApps.defaultDirectories())
                    guard let app = InstalledApps.findSource(applicationID: manifest.appBundleID, among: registered + known + installed)
                    else { throw CloneTransferError.originalMissing(manifest.sourceTitle) }
                    try CloneBackup.validateRestore(manifest, installedVersion: ClonePlist.releaseLabel(ofBundleAt: app))
                    let name = CloneNaming.available(manifest.name, existing: names)
                    let profileKey = ProfileKey.allocate(for: name, clones: existing, userHome: home)
                    let spec = CloneSpec(name: name, profileKey: profileKey, originalApp: try SourceInspection.readSource(app))
                    try Self.install(data: backup.contents, at: work.appendingPathComponent(profileKey), sourceID: manifest.appBundleID,
                                     formerFolder: manifest.folder) {
                        _ = try generator.installCopy(spec, artwork: backup.icon, in: output)
                    }
                    return profileKey
                }
            }.value
            finishAdding(profileKey)
            return nil
        } catch {
            return PlainLanguage.explain(error)
        }
    }

    nonisolated private static func install(data: URL, at root: URL, sourceID: String, formerFolder: String?,
                                            thenBuild build: () throws -> Void) throws {
        do {
            try CloneTransfer.copyData(from: data, to: root, sourceID: sourceID)
            if let formerFolder { try CloneTransfer.redirectPaths(in: root, from: formerFolder) }
            try build()
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    private func finishAdding(_ profileKey: String) {
        reloadLibrary(rebuilt: profileKey)
        open(.clone(profileKey))
    }

    private func replaceLauncher(in item: Clone, using binary: URL) async throws {
        guard let source = sourceLocation(for: item) else { throw OriginalAppError.missing(item.sourceTitle) }
        let request = CloneSpec(name: item.name, profileKey: item.profileKey, originalApp: try SourceInspection.readSource(source))
        if CloneRuntime.hasLiveProcess(item) { return }
        try await assembleProfile(spec: request, icon: .reuseArtwork, launcher: binary, replacing: item)
        notifiedProfiles.remove(item.profileKey)
    }

    private func refreshBootstraps() async {
        guard let binary = Self.locateBootstrap(), phase != .working else { return }
        activeOperations += 1
        phase = .working
        defer {
            activeOperations -= 1
            phase = .complete
        }
        let batch = pendingLauncherWork()
        var failures = [(name: String, reason: String)]()
        for item in batch.readyProfiles {
            do {
                try await replaceLauncher(in: item, using: binary)
            } catch {
                failures.append((item.name, PlainLanguage.explain(error)))
                failedRevisions.insert(item.profileKey)
            }
        }
        let awaitingExit = batch.deferredProfiles.filter { notifiedProfiles.insert($0.profileKey).inserted }
        reloadLibrary()

        if !awaitingExit.isEmpty, presentedRelease == nil {
            let names = Changelog.joinedTitles(awaitingExit.map(\.name))
            present("Quit \(names) to finish updating",
                    "This version of Clonely improves your clones. Quit \(awaitingExit.count == 1 ? "it" : "them"), then come back here and Clonely does the rest.",
                    about: awaitingExit.count == 1 ? awaitingExit[0] : nil)
        }
        if !failures.isEmpty {
            let reasons = Set(failures.map(\.reason))
            let detail = reasons.count == 1 ? reasons.first! : failures.map { "\($0.name): \($0.reason)" }.joined(separator: "\n\n")
            present("\(Changelog.joinedTitles(failures.map(\.name))) couldn\u{2019}t be updated", "\(detail)\n\nYou can still open \(failures.count == 1 ? "it" : "them") as before.")
        }
    }

    func openProfile(_ clone: Clone) {
        guard !running.contains(clone.profileKey) else { return openApplication(clone) }
        Task {
            let isFresh = Date().timeIntervalSince(verified[clone.installedBundle] ?? .distantPast) < Self.trustedSeconds
            if await !isHealthy(clone, verifyNow: !isFresh) {
                guard await repair(clone) else { return }
            }
            openApplication(clones.first { $0.profileKey == clone.profileKey } ?? clone)
        }
    }

    private func openApplication(_ item: Clone) {
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: item.installedBundle, configuration: .init())
            } catch {
                let hint = "Try again. If it still won’t open, change its icon and save to rebuild the clone and keep its data."
                present("\(item.name) couldn’t be opened", PlainLanguage.explain(error, otherwise: hint), about: item)
            }
        }
    }

    func requireClosedProfile(_ request: PendingOperation) -> Bool {
        guard CloneRuntime.hasLiveProcess(request.clone) else { return true }
        deferredOperation = request
        return false
    }

    func resumeAfterExit(_ action: PendingOperation) async {
        guard await closeProfile(action.clone) else { return }
        switch action {
        case .reviseProfile(let edit): await save(edit)
        case .removeProfile(let clone): removalCandidate = clone
        case .duplicate(let clone): transfer = TransferRequest(kind: .duplicate(clone))
        case .backUp(let clone): transfer = TransferRequest(kind: .backUp(clone))
        }
    }

    @discardableResult
    func closeProfile(_ clone: Clone) async -> Bool {
        activeOperations += 1
        defer { activeOperations -= 1 }
        let quit = await CloneRuntime.stopProcesses(clone)
        if !quit {
            present("\(clone.name) is still open",
                    "It may be asking you to save something. Switch to it, finish there, then quit it again.", about: clone)
        }
        updateRunning()
        return quit
    }

    func save(_ edit: CloneEdit) async {
        guard requireClosedProfile(.reviseProfile(edit)) else { return }
        let sourceURL = sourceLocation(for: edit.clone) ?? URL(fileURLWithPath: edit.clone.sourcePath)
        if let problem = await saveProfile(name: edit.name, sourceURL: sourceURL, icon: edit.icon, replacingKey: edit.clone.profileKey) {
            present("Your changes weren\u{2019}t saved", problem, about: edit.clone)
        } else {
            savedEdits += 1
        }
    }

    func requestDelete(_ clone: Clone) {
        guard !hasDialog else { return }
        if requireClosedProfile(.removeProfile(clone)) { removalCandidate = clone }
    }

    func requestDuplicate(_ clone: Clone) {
        guard !hasDialog else { return }
        if requireClosedProfile(.duplicate(clone)) { transfer = TransferRequest(kind: .duplicate(clone)) }
    }

    func requestBackup(_ clone: Clone) {
        guard !hasDialog else { return }
        if requireClosedProfile(.backUp(clone)) { transfer = TransferRequest(kind: .backUp(clone)) }
    }

    func requestRestore(from file: URL? = nil) {
        guard !isProcessing, !hasDialog, let file = file ?? BackupPanel.chooseFile() else { return }
        transfer = TransferRequest(kind: .restore(file))
    }

    func checkForUpdates(with monitor: ReleaseMonitor) {
        guard !hasDialog else { return }
        showsUpdateCheck = true
        Task { await monitor.requestLatestRelease() }
    }

    func presentUpdate(from monitor: ReleaseMonitor) {
        guard monitor.offer != nil else { return checkForUpdates(with: monitor) }
        guard !hasDialog else { return }
        showsUpdateCheck = true
    }

    func restart(with session: UpdateSession) {
        guard showsUpdateCheck || !hasDialog else { return }
        showsUpdateCheck = true
        session.install { [weak self] in
            while self?.isProcessing == true { try? await Task.sleep(nanoseconds: 100_000_000) }
        } quit: { NSApp.terminate(nil) }
    }

    func requestNewClone(from sourceURL: URL? = nil) {
        guard !isProcessing, !hasDialog else { return }
        newCloneRequest = NewCloneRequest(sourceURL: sourceURL, isFirst: clones.isEmpty)
    }

    func revealApp(_ clone: Clone) {
        NSWorkspace.shared.activateFileViewerSelecting([clone.installedBundle])
    }

    func formattedSize(of clone: Clone) -> String {
        guard let size = storageBytes[clone.profileKey] else { return "\u{2013}" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    func formattedSize(of members: [Clone]) -> String {
        guard members.contains(where: { storageBytes[$0.profileKey] != nil }) else { return "\u{2013}" }
        let total = members.reduce(Int64(0)) { $0 + (storageBytes[$1.profileKey] ?? 0) }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    func showProfileInFinder(_ clone: Clone) {
        try? CloneData.prepare(clone.browserData)
        NSWorkspace.shared.activateFileViewerSelecting([clone.browserData])
    }

    func assignLinks(to item: Clone) {
        assign(item.linkSchemes, to: item.installedBundle)
    }

    func restoreSourceLinks(_ item: Clone) {
        guard let source = sourceLocation(for: item), Bundle(url: source)?.bundleIdentifier == item.sourceID else {
            present("Sign-in links weren’t changed", OriginalAppError.missing(item.sourceTitle).explanation, about: item)
            return
        }
        assign(item.linkSchemes, to: source)
    }

    private func assign(_ links: [String], to destination: URL) {
        for link in links {
            SchemeRegistry.registerApp(sourceURL: destination, forScheme: link) { [weak self] failure in
                guard let failure else { return }
                Task { @MainActor in self?.presentLinkProblem(failure) }
            }
        }
    }

    private func presentLinkProblem(_ error: Error) {
        present("Sign-in links weren\u{2019}t changed",
                PlainLanguage.explain(error, otherwise: "macOS asks before it changes which app opens a link. Try again and choose Allow."))
    }

    func confirmRemoval(_ clone: Clone, removeProfile: Bool) {
        guard requireClosedProfile(.removeProfile(clone)) else { return }
        do {
            try CloneStore.trashInstallation(clone, removeProfile: removeProfile)
        } catch {
            present("\(clone.name) wasn\u{2019}t fully deleted", PlainLanguage.explain(error), about: clone)
        }
        reloadLibrary()
    }
}
