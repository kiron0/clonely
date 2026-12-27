import Foundation

public struct ElectronSession {
    private let sourceID: String
    private let browserData: URL
    private var isVSCode: Bool { sourceID == CodeEditor.bundleID }
    private var root: URL { browserData.deletingLastPathComponent() }

    public init(sourceID: String, browserData: URL) {
        self.sourceID = sourceID
        self.browserData = browserData
    }

    public func commandLine(executable path: String) -> [String] {
        var command = [path, "--user-data-dir=\(browserData.path)", "--use-mock-keychain"]
        if sourceID == DiscordLauncher.bundleID { command.append("--multi-instance") }
        if isVSCode { command += CodeEditor.options(in: root) }
        if sourceID.split(separator: ".", omittingEmptySubsequences: false).starts(with: ["com", "mongodb", "compass"]) {
            command.append("--ignore-additional-command-line-flags")
        }
        return command
    }

    public func profileEnvironment(for app: URL, fileExists exists: (String) -> Bool) -> [String: String] {
        if sourceID == DiscordLauncher.bundleID { return ["DISCORD_USER_DATA_DIR": browserData.path] }
        if isVSCode { return CodeEditor.environment(in: root) }
        if sourceID == ClaudeCode.bundleID { return ClaudeCode.environment(in: root) }
        if sourceID == "com.openai.codex" || exists(app.appending(path: "Contents/Resources/codex-cli").path) {
            return ["CODEX_HOME": root.appending(path: "codex-home").path]
        }
        return [:]
    }

    public func prepareFolders() throws {
        if isVSCode { try CodeEditor.linkUserData(browserData) }
    }
}
