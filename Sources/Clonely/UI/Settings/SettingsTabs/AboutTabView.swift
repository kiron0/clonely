import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct AboutTabView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    @EnvironmentObject private var updateSession: UpdateSession
    @EnvironmentObject private var preferences: ConfigStore
    @Environment(\.contentWidth) private var contentWidth
    @State private var hasCopied = false

    var body: some View {
        hero
        SettingsSection(title: "Updates") {
            SettingsToggle(title: "Check for updates automatically", detail: "Once a day, from GitHub. Nothing about your clones is sent.",
                           isOn: Binding(get: { releaseMonitor.pollsForReleases }, set: { releaseMonitor.pollsForReleases = $0 }))
            SettingsDivider()
            SettingsToggle(title: "Download updates automatically", detail: "Clonely gets the new version ready. You choose when to restart.",
                           isOn: Binding(get: { releaseMonitor.pollsForReleases && preferences.downloadsUpdates },
                                         set: { preferences.downloadsUpdates = $0 }))
                .disabled(!releaseMonitor.pollsForReleases)
                .opacity(releaseMonitor.pollsForReleases ? 1 : 0.45)
            SettingsDivider()
            SettingsRow(title: "What\u{2019}s new", detail: "The changes in this version") {
                button("Read") { state.presentChangelog() }.disabled(!state.canShowChangelog)
            }
        }
        SettingsSection(title: "Help and support") {
            SettingsRow(title: "Clonely Help", detail: "Short answers to common questions") {
                button("Open") { HelpTopic.help.open(in: state) }
            }
            SettingsDivider()
            SettingsRow(title: "Privacy Policy", detail: "What stays on your Mac, and what goes online") {
                button("Open") { HelpTopic.privacy.open(in: state) }
            }
            SettingsDivider()
            SettingsRow(title: "Report a problem", detail: "Copy a report first and paste it in. It holds versions, app names and error codes, not the names of your clones.",
                        stacksWhenNarrow: true) {
                button(hasCopied ? "Copied" : "Copy report", action: copyReport)
                button("Open GitHub") { NSWorkspace.shared.open(ClonelyConfig.issuesURL) }
            }
            SettingsDivider()
            SettingsRow(title: "Buy me a coffee", detail: "Support the development of Clonely") {
                button("Open") { NSWorkspace.shared.open(ClonelyConfig.coffeeURL) }
            }
        }
        SettingsSection(title: "More apps for your Mac") {
            ForEach(ClonelyConfig.siblings, id: \.name) { app in
                if app.name != ClonelyConfig.siblings.first?.name { SettingsDivider() }
                SettingsRow(title: app.name, detail: app.summary) {
                    button("Visit") { NSWorkspace.shared.open(app.url) }
                        .help(app.url.absoluteString)
                        .accessibilityLabel("Visit \(app.name)")
                }
            }
        }
        footer
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
    }

    private var hero: some View {
        let layout = contentWidth < Breakpoint.singleColumn
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            HStack(spacing: 16) {
                Image("Logo").resizable().frame(width: 76, height: 76).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Clonely").heading(.dialog)
                    Text("Run a second copy of an app, with its own sign-in").font(Typeface.body(.small)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(status).font(Typeface.body(.caption)).foregroundStyle(Palette.faint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if let update = releaseMonitor.offer {
                    if updateSession.isReady(for: update) {
                        Button("Restart and update") { state.restart(with: updateSession) }
                            .buttonStyle(PillButtonStyle(kind: .primary))
                    } else {
                        Button("Update to \(update.version)") { state.presentUpdate(from: releaseMonitor) }
                            .buttonStyle(PillButtonStyle(kind: .primary))
                    }
                } else {
                    Button("Check for updates") { state.checkForUpdates(with: releaseMonitor) }
                        .buttonStyle(PillButtonStyle(kind: .primary))
                }
            }
        }
        .padding(20)
        .card()
    }

    private var status: String {
        if let update = releaseMonitor.offer { return "Version \(update.version) is available." }
        return "Version \(ClonelyConfig.releaseNumber)\(releaseMonitor.lookupState == .current ? " is the latest" : "")"
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("Typefaces: Unbounded, Onest and JetBrains Mono, under the SIL Open Font License")
                .foregroundStyle(Palette.faint)
                .multilineTextAlignment(.center)
            HStack(spacing: 4) {
                Text("Developed by").foregroundStyle(Palette.faint)
                Link(ClonelyConfig.developer, destination: ClonelyConfig.developerURL)
                    .foregroundStyle(Palette.accent)
                    .underline()
                    .help(ClonelyConfig.developerURL.absoluteString)
            }
        }
        .font(Typeface.body(.caption))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func copyReport() {
        let report = Diagnostics.report(
            releaseNumber: ClonelyConfig.releaseNumber,
            system: "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            clones: state.clones, running: state.running, damaged: state.damaged,
            problems: ProblemLabel.recent)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        hasCopied = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            hasCopied = false
        }
    }
}
