import ClonelyUI
import SwiftUI

struct NotificationsTabView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var preferences: ConfigStore

    var body: some View {
        SettingsSection {
            SettingsToggle(title: "Show notifications", detail: "macOS asks for your permission the first time",
                           isOn: Binding(get: { preferences.notifies }, set: set))
        }
        SettingsSection(title: "Tell me about") {
            Group {
                SettingsToggle(title: "New versions of Clonely", isOn: $preferences.notifiesUpdates)
                SettingsDivider()
                SettingsToggle(title: "Clones that need attention",
                               detail: "For example when one can\u{2019}t be opened or has to quit to update",
                               isOn: $preferences.notifiesClones)
            }
            .disabled(!preferences.notifies)
        }
    }

    private func set(_ isOn: Bool) {
        guard isOn else { preferences.notifies = false; return }
        Task {
            preferences.notifies = await NotificationService.shared.requestPermission()
            if !preferences.notifies {
                state.present("Notifications are turned off for Clonely",
                              "Open System Settings \u{203A} Notifications \u{203A} Clonely and allow them, then turn this on again.")
            }
        }
    }
}
