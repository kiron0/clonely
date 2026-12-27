import SwiftUI

struct SettingsView: View {
    let tab: SettingsTab

    var body: some View {
        PageHeader(title: tab.title, subtitle: tab.subtitle) {}
        switch tab {
        case .general: GeneralTabView()
        case .appearance: AppearanceTabView()
        case .clones: ClonesTabView()
        case .notifications: NotificationsTabView()
        case .privacy: PrivacyTabView()
        case .about: AboutTabView()
        }
    }
}
