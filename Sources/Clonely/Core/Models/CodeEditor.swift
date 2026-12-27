import Foundation

enum CodeEditor {
    static let bundleID = "com.microsoft.VSCode"
    static let userDataName = "user-data"

    private static let sharingFamily = "com.google.antigravity"

    static func sharesData(_ app: URL, applicationID id: String) -> Bool {
        id.hasPrefix(sharingFamily) || id != bundleID && isBuiltOnVSCode(app)
    }

    private static func isBuiltOnVSCode(_ app: URL) -> Bool {
        guard let data = try? Data(contentsOf: app.appending(path: "Contents/Resources/app/product.json")),
              let product = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return product["dataFolderName"] is String
    }

    static func options(in root: URL) -> [String] {
        [("agent-plugins-dir", "agent-plugins"), ("agents-user-data-dir", "agents-data"), ("agents-extensions-dir", "agents-extensions")]
            .map { "--\($0)=\(root.appending(path: $1).path)" }
    }

    static func environment(in root: URL) -> [String: String] {
        ["VSCODE_PORTABLE": root.path, "COPILOT_HOME": root.appending(path: "copilot").path]
    }

    static func linkUserData(_ browserData: URL) throws {
        let link = browserData.deletingLastPathComponent().appending(path: userDataName)
        let files = FileManager.default
        let target = browserData.lastPathComponent
        if let current = try? files.destinationOfSymbolicLink(atPath: link.path) {
            if current == target { return }
            try files.removeItem(at: link)
        }
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: target)
    }
}
