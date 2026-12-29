import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct UpdateDialogView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    @EnvironmentObject private var updateSession: UpdateSession
    let dismiss: () -> Void

    private enum Mark { case progress, offer, success, warning }

    private struct Content {
        let mark: Mark
        let title: String
        let message: String
        var detail: AnyView?
        var actions: [DialogAction] = []
    }

    var body: some View {
        let shown = content
        ClonelyDialog(icon: NSApp.applicationIconImage, title: shown.title, message: shown.message,
                      detail: shown.detail, actions: shown.actions)
            .overlay(alignment: .topLeading) { badge(shown.mark).offset(x: 56, y: 56) }
            .background {
                Button("Close", action: close).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
            }
            .task(id: releaseMonitor.offer?.version) {
                if let update = releaseMonitor.offer {
                    await updateSession.loadNotes(for: update, newerThan: ClonelyConfig.releaseNumber)
                }
            }
    }

    private func badge(_ mark: Mark) -> some View {
        Group {
            switch mark {
            case .progress: Spinner(size: 14)
            case .offer: ClonelyGlyph(name: .plus, size: 14).foregroundStyle(Palette.accent)
            case .success: ClonelyGlyph(name: .check, size: 18).foregroundStyle(Palette.accent)
            case .warning: ClonelyGlyph(name: .warning, size: 14).foregroundStyle(Palette.warning)
            }
        }
        .frame(width: 22, height: 22)
        .background { Circle().fill(Palette.sheet) }
        .overlay { Circle().strokeBorder(Palette.border) }
        .accessibilityHidden(true)
    }

    private var content: Content {
        let version = updateSession.release?.version ?? ""
        switch updateSession.phase {
        case .idle: return lookup
        case .downloading(let progress):
            return Content(mark: .progress, title: "Downloading Clonely \(version)\u{2026}", message: Self.amount(progress),
                           detail: AnyView(DownloadBar(fraction: progress.fraction)),
                           actions: [DialogAction(updateSession.isInBackground ? "Hide" : "Cancel", perform: close)])
        case .checking:
            return Content(mark: .progress, title: "Checking Clonely \(version)\u{2026}",
                           message: "Making sure the download is complete and comes from Clonely.",
                           actions: [DialogAction(updateSession.isInBackground ? "Hide" : "Cancel", perform: close)])
        case .ready:
            return Content(mark: .success, title: "Clonely \(version) is ready",
                           message: "It\u{2019}s downloaded and checked. Clonely closes, installs it and opens again. Your clones and their data stay as they are.",
                           actions: [
                               DialogAction("Later", kind: .quiet, perform: close),
                               DialogAction("Restart and update", kind: .primary, role: .confirm) { state.restart(with: updateSession) },
                           ])
        case .restarting:
            return Content(mark: .progress, title: "Restarting Clonely\u{2026}",
                           message: "Clonely closes when it has finished its current work, then opens as \(version).")
        case .failed(let problem): return failure(problem, version: version)
        }
    }

    private var lookup: Content {
        if let update = releaseMonitor.offer {
            return Content(mark: .offer, title: "Clonely \(update.version) is available",
                           message: "You have \(ClonelyConfig.releaseNumber).",
                           detail: updateSession.notes.isEmpty ? nil : AnyView(UpdateNotes(entries: updateSession.notes)),
                           actions: [
                               DialogAction("Later", kind: .quiet, perform: close),
                               DialogAction("Update now", kind: .primary, role: .confirm) { updateSession.start(update) },
                           ])
        }
        switch releaseMonitor.lookupState {
        case .idle, .checking:
            return Content(mark: .progress, title: "Checking for updates\u{2026}", message: "Asking GitHub for the newest version of Clonely.",
                           actions: [DialogAction("Cancel", perform: close)])
        case .current:
            return Content(mark: .success, title: "You\u{2019}re up to date",
                           message: "Clonely \(ClonelyConfig.releaseNumber) is the newest version.",
                           actions: [DialogAction("OK", kind: .primary, role: .confirm, perform: close)])
        case .unreachable:
            return unanswered("GitHub didn\u{2019}t answer. Check your internet connection, then try again.")
        case .throttled:
            return unanswered("GitHub is getting too many requests from your network. Wait a few minutes, then try again.")
        }
    }

    private func unanswered(_ message: String) -> Content {
        Content(mark: .warning, title: "Couldn\u{2019}t check for updates", message: message,
                actions: retry { Task { await releaseMonitor.requestLatestRelease() } })
    }

    private func failure(_ problem: UpdateProblem, version: String) -> Content {
        let title = "Clonely wasn\u{2019}t updated"
        let again = retry { updateSession.release.map { updateSession.start($0) } }
        switch problem {
        case .downloadFailed:
            return Content(mark: .warning, title: title, message: "The download didn\u{2019}t finish. Check your internet connection, then try again.", actions: again)
        case .requestThrottled:
            return Content(mark: .warning, title: title, message: "GitHub is getting too many requests from your network. Wait a few minutes, then try again.", actions: again)
        case .checksumMismatch:
            return Content(mark: .warning, title: title, message: "The download was damaged, so Clonely didn\u{2019}t use it. Try again.", actions: again)
        case .untrustedApp:
            return Content(mark: .warning, title: title, message: "The download didn\u{2019}t pass Clonely\u{2019}s signature check, so it wasn\u{2019}t used. You still have \(ClonelyConfig.releaseNumber).", actions: again)
        case .needsNewerSystem(let system):
            return Content(mark: .warning, title: title, message: "Clonely \(version) needs macOS \(system) or later. You can keep using \(ClonelyConfig.releaseNumber).",
                           actions: [DialogAction("OK", kind: .primary, role: .confirm, perform: close)])
        case .unpackingFailed:
            return Content(mark: .warning, title: title, message: "The new version couldn\u{2019}t be unpacked. Check that your Mac has free space, then try again.", actions: again)
        case .installerFailed:
            return Content(mark: .warning, title: title, message: "Clonely couldn\u{2019}t start installing the new version. You still have \(ClonelyConfig.releaseNumber).", actions: again)
        }
    }

    private func retry(_ action: @escaping () -> Void) -> [DialogAction] {
        [DialogAction("Cancel", kind: .quiet, perform: close), DialogAction("Try again", kind: .primary, role: .confirm, perform: action)]
    }

    private func close() {
        guard updateSession.phase != .restarting else { return }
        updateSession.leave()
        dismiss()
    }

    private static func amount(_ progress: DownloadProgress) -> String {
        func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        guard progress.total > 0 else { return "Starting the download." }
        let amount = "\(size(progress.received)) of \(size(progress.total))"
        return progress.bytesPerSecond > 0 ? "\(amount), \(size(progress.bytesPerSecond)) per second" : amount
    }
}

private struct DownloadBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(Palette.borderStrong)
                .overlay(alignment: .leading) { Capsule().fill(Palette.accent).frame(width: geometry.size.width * fraction) }
        }
        .frame(height: 6)
        .accessibilityRepresentation { ProgressView(value: fraction) }
    }
}

private struct UpdateNotes: View {
    private static let limit = 5
    let entries: [ChangelogEntry]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(entries.prefix(Self.limit)) { entry in
                    if entries.count > 1 { Text("Version \(entry.version)").font(Typeface.strong()).foregroundStyle(Palette.text) }
                    ChangeList(changes: entry.changes)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(maxHeight: 220)
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.border) }
    }
}
