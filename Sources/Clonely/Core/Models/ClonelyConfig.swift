import Foundation

enum ClonelyConfig {
    static let developer = "Toufiq Hasan Kiron"
    static let developerURL = URL(string: "https://kiron.dev")!
    static let helpURL = URL(string: "https://clonely.kiron.dev/help")!
    static let privacyURL = URL(string: "https://clonely.kiron.dev/privacy")!
    static let coffeeURL = URL(string: "https://buymeacoffee.com/_thk")!
    static let issuesURL = URL(string: "https://github.com/kiron0/clonely/issues/new")!
    static let changelogURL = URL(string: "https://github.com/kiron0/clonely/releases")!
    static let latestReleaseURL = URL(string: "https://api.github.com/repos/kiron0/clonely/releases/latest")!

    static let siblings: [(name: String, summary: String, url: URL)] = [
        ("QuitX", "Quit apps and clean up from the menu bar", URL(string: "https://quitx.kiron.dev")!),
        ("Keyli", "An on-screen keyboard that keeps your focus", URL(string: "https://keyli.kiron.dev")!),
        ("Hopilo", "Continue any AI session in another AI", URL(string: "https://hopilo.kiron.dev")!),
    ]

    static var releaseNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    static let installCommand = "curl -fsSL https://clonely.kiron.dev/install | bash"
}
