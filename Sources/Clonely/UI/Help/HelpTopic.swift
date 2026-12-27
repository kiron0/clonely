import AppKit
import SwiftUI

enum HelpTopic: CaseIterable, Identifiable {
    case help, privacy, presentedRelease, report

    var id: Self { self }

    var menuTitle: String {
        switch self {
        case .help: return "Clonely Help"
        case .privacy: return "Privacy Policy"
        case .presentedRelease: return "What\u{2019}s New"
        case .report: return "Report a Problem\u{2026}"
        }
    }

    var opensWindow: Bool { self == .presentedRelease }

    @MainActor
    func open(in state: MainViewModel) {
        switch self {
        case .help: NSWorkspace.shared.open(ClonelyConfig.helpURL)
        case .privacy: NSWorkspace.shared.open(ClonelyConfig.privacyURL)
        case .presentedRelease: state.presentChangelog()
        case .report: NSWorkspace.shared.open(ClonelyConfig.issuesURL)
        }
    }
}

struct HelpMenuItems: View {
    @EnvironmentObject private var state: MainViewModel
    let showWindow: () -> Void

    var body: some View {
        ForEach(HelpTopic.allCases) { topic in
            Button(topic.menuTitle) {
                if topic.opensWindow { showWindow() }
                topic.open(in: state)
            }
        }
    }
}
