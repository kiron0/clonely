import ClonelyUI
import SwiftUI

struct ClonesTabView: View {
    @EnvironmentObject private var preferences: ConfigStore

    var body: some View {
        SettingsSection(title: "New clones") {
            SettingsRow(title: "Starting icon", detail: "You can change it for each clone", stacksWhenNarrow: true) {
                SegmentedPicker("Starting icon", selection: $preferences.defaultIcon,
                                options: [(.sourceArtwork, "Original"), (.marked, "With badge")])
            }
            SettingsDivider()
            SettingsToggle(title: "Open right after creating", detail: "Starts the new clone so you can sign in",
                           isOn: $preferences.opensAfterCreating)
        }
        SettingsSection(title: "While they are open") {
            SettingsToggle(title: "Keep sign-in links with the app you\u{2019}re using",
                           detail: "A sign-in that opens your browser returns to the copy you used last. Discord isn\u{2019}t included.",
                           isOn: $preferences.routesLinks)
            SettingsDivider()
            SettingsToggle(title: "Offer to relaunch after an update",
                           detail: "When the original app updates, Clonely asks before relaunching an open clone. Discord isn\u{2019}t included.",
                           isOn: $preferences.suggestsRelaunch)
        }
    }
}
