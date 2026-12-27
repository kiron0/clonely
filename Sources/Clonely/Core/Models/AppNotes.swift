import Foundation

public enum AppNotes {
    public static func lines(for app: URL, applicationID id: String) -> [String] {
        firstSteps(in: app, id) + limits(for: app, applicationID: id)
    }

    public static func limits(for app: URL, applicationID id: String) -> [String] {
        guard id != DiscordLauncher.bundleID else { return [] }
        let rights = SignedRights(app)
        let hasOwnNotes = [ClaudeCode.bundleID, "com.openai.codex"].contains(id)
        return makerFeatures(id) + (hasOwnNotes ? [] : helperNote(rights.helpers)) + signInNote(rights)
    }

    private static func helperNote(_ names: [String]) -> [String] {
        names.isEmpty ? [] : ["\(Changelog.joinedTitles(names)) may not work in a clone."]
    }

    private static func signInNote(_ rights: SignedRights) -> [String] {
        switch (rights.usesPasskeys, rights.usesWorkSignIn) {
        case (true, true): return ["Passkeys and Microsoft work sign-in don\u{2019}t work in a clone. Sign in another way."]
        case (true, false): return ["Passkeys don\u{2019}t work in a clone. Sign in another way."]
        case (false, true): return ["Microsoft work sign-in doesn\u{2019}t work in a clone. Sign in another way."]
        case (false, false): return []
        }
    }

    public static func sharesFiles(applicationID id: String) -> Bool { id != DiscordLauncher.bundleID }

    private static func makerFeatures(_ id: String) -> [String] {
        switch id {
        case ClaudeCode.bundleID:
            return ["Local devices only works in the original."]
        case "com.openai.codex":
            return ["Skydive, Computer Use, ChatGPT Dot and tasks on this Mac only work in the original.",
                    "ChatGPT\u{2019}s built-in app tools and push notifications don\u{2019}t work in a clone."]
        default:
            return []
        }
    }

    private static func firstSteps(in app: URL, _ id: String) -> [String] {
        switch id {
        case DiscordLauncher.bundleID:
            return ["It downloads its own copy of Discord on first open. Allow about 2 GB.",
                    "The Dock may show Discord\u{2019}s own name and icon."]
        case ClaudeCode.bundleID:
            return ["macOS may ask for your Mac password. Choose Always Allow.",
                    "Claude Code starts without your settings, skills and history."]
        case CodeEditor.bundleID:
            return ["It starts without your extensions."]
        default:
            let hasCodex = id == "com.openai.codex" || FileManager.default.fileExists(atPath: app.appending(path: "Contents/Resources/codex-cli").path)
            return hasCodex ? ["Codex starts without your settings, MCP servers and plugins."] : []
        }
    }
}

public extension AppSupport {
    func matches(_ query: String) -> Bool { CloneFilter.includesQuery(name: name, sourcePath: url.path, query: query) }
}
