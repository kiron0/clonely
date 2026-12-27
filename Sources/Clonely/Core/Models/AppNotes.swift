import Foundation

public enum AppNotes {
    public static func lines(for app: URL, applicationID id: String) -> [String] {
        specific(to: app, id) + ["Passkeys don\u{2019}t work in a clone. Sign in another way."]
    }

    public static func sharesFiles(applicationID id: String) -> Bool { id != DiscordLauncher.bundleID }

    private static func specific(to app: URL, _ id: String) -> [String] {
        switch id {
        case DiscordLauncher.bundleID:
            return ["It downloads its own copy of Discord on first open. Allow about 2 GB.",
                    "The Dock may show Discord\u{2019}s own name and icon."]
        case ClaudeCode.bundleID:
            return ["macOS may ask for your Mac password. Choose Always Allow.",
                    "Claude Code starts without your settings, skills and history.",
                    "Local devices only works in the original."]
        case CodeEditor.bundleID:
            return ["It starts without your extensions."]
        default:
            let isChatGPT = id == "com.openai.codex"
            let hasCodex = isChatGPT || FileManager.default.fileExists(atPath: app.appending(path: "Contents/Resources/codex-cli").path)
            return (hasCodex ? ["Codex starts without your settings, MCP servers and plugins."] : [])
                + (isChatGPT ? ["Skydive only works in the original. Computer Use and ChatGPT Dot may not work in a clone."] : [])
        }
    }
}

public extension AppSupport {
    func matches(_ query: String) -> Bool { CloneFilter.includesQuery(name: name, sourcePath: url.path, query: query) }
}
