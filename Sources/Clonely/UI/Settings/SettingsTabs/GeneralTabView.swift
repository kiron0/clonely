import AppKit
import ClonelyKit
import ClonelyUI
import ServiceManagement
import SwiftUI

struct GeneralTabView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        SettingsSection(title: "Startup") {
            SettingsToggle(title: "Open at login", detail: "Clonely starts when you log in to your Mac",
                           isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
            SettingsDivider()
            SettingsToggle(title: "Start in the background", detail: "Only the menu bar icon appears when Clonely starts",
                           isOn: $preferences.startsInBackground)
                .disabled(!preferences.showsMenuBarItem)
        }
        SettingsSection(title: "Menu bar") {
            SettingsToggle(title: "Show the menu bar icon", detail: "Open and quit clones without the main window",
                           isOn: $preferences.showsMenuBarItem)
            SettingsDivider()
            Group {
                SettingsRow(title: "Icon click", detail: "What opens when you click the icon. Right-click always shows a short menu.",
                            stacksWhenNarrow: true) {
                    SegmentedPicker("Icon click", selection: $preferences.iconClick,
                                    options: [(.panel, "Quick panel"), (.overview, "Overview")])
                }
                SettingsDivider()
                SettingsToggle(title: "Show how many are running", detail: "A number next to the icon",
                               isOn: $preferences.showsRunningCount)
            }
            .disabled(!preferences.showsMenuBarItem)
        }
        SettingsSection(title: "Window") {
            SettingsToggle(title: "Keep running when the window is closed", detail: "Clonely stays in the menu bar until you quit it",
                           isOn: $preferences.keepsRunning)
                .disabled(!preferences.showsMenuBarItem)
            SettingsDivider()
            SettingsToggle(title: "Always show in the Dock", detail: "Turn this off to show the Dock icon only while the window is open",
                           isOn: $preferences.showsDockIcon)
                .disabled(!preferences.showsMenuBarItem)
        }
        SettingsSection(title: "Global shortcut") {
            SettingsRow(title: "Quick panel", detail: "Opens the panel from any app. Press Esc to stop recording.") {
                ShortcutRecorderView(shortcut: $preferences.shortcut)
            }
            .disabled(!preferences.showsMenuBarItem)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            state.present("Login setting wasn\u{2019}t changed",
                          PlainLanguage.explain(error, otherwise: "Move Clonely to your Applications folder, then try again. You can also add it in System Settings \u{203A} General \u{203A} Login Items."))
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
        if isOn, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
