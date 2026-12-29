import ClonelyKit
import ClonelyUI
import ServiceManagement
import SwiftUI

struct PrivacyTabView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    @State private var isChecking = false
    @State private var result: String?
    @State private var redrawResult: String?
    @State private var isRedrawing = false

    private var leftoverText: String {
        if state.leftovers.isEmpty { return "Nothing is left behind" }
        let size = ByteCountFormatter.string(fromByteCount: state.leftoverSize, countStyle: .file)
        return "\(state.leftovers.count == 1 ? "1 folder" : "\(state.leftovers.count) folders"), \(size). It may still contain signed-in accounts. A new clone with the same app and name can use it."
    }

    private var unclaimedText: String {
        let names = Changelog.joinedTitles(state.unclaimedData.map(\.lastPathComponent))
        return "Clonely has data for \(names), but can\u{2019}t find the clone. If you moved it, put it back in \(state.installFolder.path)."
    }

    var body: some View {
        SettingsSection(title: "Privacy") {
            SettingsRow(title: "Network", detail: "Clonely has no account, tracking or analytics. It only asks GitHub for new versions, which you can turn off in About, and downloads one when you choose Update or turn on automatic downloads.") { EmptyView() }
            SettingsDivider()
            SettingsRow(title: "Who can read it", detail: "Only your macOS account can open a clone\u{2019}s data folder") { EmptyView() }
        }
        SettingsSection(title: "Storage") {
            SettingsRow(title: "Space used", detail: "Sign-ins, settings and history of all clones") {
                Text(state.formattedSize(of: state.clones)).font(Typeface.data(.caption)).foregroundStyle(Palette.muted)
            }
            SettingsDivider()
            SettingsRow(title: "Data folder", detail: "One folder for each clone") {
                Button("Show") { state.revealDataFolder() }.buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
            }
            SettingsDivider()
            SettingsRow(title: "Data from deleted clones", detail: leftoverText) {
                Button("Delete\u{2026}", action: askToDiscard)
                    .buttonStyle(PillButtonStyle(kind: .danger, isCompact: true))
                    .disabled(state.leftovers.isEmpty)
            }
            if !state.unclaimedData.isEmpty {
                SettingsDivider()
                SettingsRow(title: "Clone not found", detail: unclaimedText) {
                    Button("Show") { state.revealUnclaimedData() }
                        .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                }
            }
        }
        SettingsSection(title: "Care") {
            SettingsRow(title: "Check every clone", detail: result ?? "Looks for clones that macOS would refuse to open") {
                if isChecking { Spinner() }
                Button("Check", action: findUnusedProfiles)
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .disabled(isChecking || state.isProcessing)
            }
            SettingsDivider()
            SettingsRow(title: "Redraw badges", detail: redrawResult ?? "Use this after you change your Mac\u{2019}s icon style. Each badge is drawn again on the current icon.") {
                if isRedrawing { Spinner() }
                Button("Redraw", action: redraw)
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .disabled(isRedrawing || state.isProcessing)
            }
            SettingsDivider()
            SettingsRow(title: "Reset settings", detail: "Puts every setting back. Your clones and their data stay.") {
                Button("Reset\u{2026}", action: askToReset).buttonStyle(PillButtonStyle(kind: .danger, isCompact: true))
            }
        }
        SettingsSection(title: "Backups (optional)") {
            SettingsRow(title: "Restore a backup", detail: "Adds the clone again with its data. To make one, open a clone and choose Back up.") {
                Button("Choose\u{2026}") { state.requestRestore() }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .disabled(state.isProcessing)
            }
        }
        .task(id: state.clones) { await state.measureLeftovers() }
    }

    private func findUnusedProfiles() {
        isChecking = true
        Task {
            result = await state.checkEveryClone()
            isChecking = false
        }
    }

    private func redraw() {
        isRedrawing = true
        Task {
            redrawResult = await state.redrawIcons(of: state.clones)
            isRedrawing = false
        }
    }

    private func askToDiscard() {
        state.confirmation = Confirmation(
            title: "Delete data from old clones?",
            message: "This holds the sign-ins and settings you kept when you deleted: \(Changelog.joinedTitles(state.leftovers.map(\.lastPathComponent))). It goes to the Trash.",
            button: "Move to Trash") { state.discardLeftovers() }
    }

    private func askToReset() {
        state.confirmation = Confirmation(
            title: "Reset all settings?",
            message: "Theme, menu bar, shortcut, opening at login and the rest go back to how they were at first. Your clones aren\u{2019}t affected.",
            button: "Reset settings") {
                preferences.reset()
                releaseMonitor.pollsForReleases = true
                try? SMAppService.mainApp.unregister()
            }
    }
}
