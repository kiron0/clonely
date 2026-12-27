import CoreServices
import Foundation

public enum AppRegistry {
    private static let tool = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks"
        + "/LaunchServices.framework/Support/lsregister")

    static func add(_ app: URL) {
        LSRegisterURL(app as CFURL, true)
    }

    static func forget(_ apps: [URL]) {
        guard !apps.isEmpty, FileManager.default.isExecutableFile(atPath: tool.path) else { return }
        let process = Process()
        process.executableURL = tool
        process.arguments = ["-u"] + apps.map(\.path)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return }
        process.waitUntilExit()
    }
}
