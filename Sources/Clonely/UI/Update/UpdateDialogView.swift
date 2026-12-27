import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct UpdateDialogView: View {
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    let dismiss: () -> Void

    var body: some View {
        ClonelyDialog(icon: NSApp.applicationIconImage, title: title, message: message, actions: actions)
            .overlay(alignment: .topLeading) { mark.offset(x: 56, y: 56) }
            .background {
                Button("Close", action: dismiss).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
            }
    }

    @ViewBuilder
    private var mark: some View {
        Group {
            if releaseMonitor.offer != nil {
                ClonelyGlyph(name: .plus, size: 14).foregroundStyle(Palette.accent)
            } else {
                switch releaseMonitor.lookupState {
                case .idle, .checking: Spinner(size: 14)
                case .current: ClonelyGlyph(name: .check, size: 18).foregroundStyle(Palette.accent)
                case .unreachable, .throttled: ClonelyGlyph(name: .warning, size: 14).foregroundStyle(Palette.warning)
                }
            }
        }
        .frame(width: 22, height: 22)
        .background { Circle().fill(Palette.sheet) }
        .overlay { Circle().strokeBorder(Palette.border) }
        .accessibilityHidden(true)
    }

    private var title: String {
        if let update = releaseMonitor.offer { return "Clonely \(update.version) is available" }
        switch releaseMonitor.lookupState {
        case .idle, .checking: return "Checking for updates\u{2026}"
        case .current: return "You\u{2019}re up to date"
        case .unreachable, .throttled: return "Couldn\u{2019}t check for updates"
        }
    }

    private var message: String {
        if releaseMonitor.offer != nil {
            return "You have \(ClonelyConfig.releaseNumber). Download the new version and replace Clonely in your Applications folder. Your clones and their data stay as they are."
        }
        switch releaseMonitor.lookupState {
        case .idle, .checking: return "Asking GitHub for the newest version of Clonely."
        case .current: return "Clonely \(ClonelyConfig.releaseNumber) is the newest version."
        case .unreachable: return "GitHub didn\u{2019}t answer. Check your internet connection, then try again."
        case .throttled: return "GitHub is getting too many requests from your network. Wait a few minutes, then try again."
        }
    }

    private var actions: [DialogAction] {
        if let update = releaseMonitor.offer {
            return [
                DialogAction("Later", kind: .quiet, perform: dismiss),
                DialogAction("Download", kind: .primary, role: .confirm) {
                    NSWorkspace.shared.open(update.url)
                    dismiss()
                },
            ]
        }
        switch releaseMonitor.lookupState {
        case .idle, .checking: return [DialogAction("Cancel", perform: dismiss)]
        case .current: return [DialogAction("OK", kind: .primary, role: .confirm, perform: dismiss)]
        case .unreachable, .throttled:
            return [
                DialogAction("Cancel", kind: .quiet, perform: dismiss),
                DialogAction("Try again", kind: .primary, role: .confirm) { Task { await releaseMonitor.requestLatestRelease() } },
            ]
        }
    }
}
