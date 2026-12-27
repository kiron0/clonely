import Foundation

public enum CloneData {
    public static func profileRoot(_ home: String) -> URL {
        URL(fileURLWithPath: home, isDirectory: true).appending(path: "Library/Application Support/Clonely")
    }

    public static func browserFolder(profileKey key: String, userHome home: String) -> URL {
        profileRoot(home).appending(path: key).appending(path: "data")
    }

    public static func createPrivateDirectory(at url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    public static func prepare(_ browserData: URL) throws {
        try createPrivateDirectory(at: browserData.deletingLastPathComponent())
        try createPrivateDirectory(at: browserData)
    }

    static func systemLeftovers(applicationID: String, library: URL) -> [URL] {
        [
            "Preferences/\(applicationID).plist",
            "Caches/\(applicationID)",
            "HTTPStorages/\(applicationID)",
            "HTTPStorages/\(applicationID).binarycookies",
            "Saved Application State/\(applicationID).savedState",
            "WebKit/\(applicationID)",
        ].map { library.appendingPathComponent($0) }
    }
}
