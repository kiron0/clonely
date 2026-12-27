import Foundation
import Security

struct SystemTool {
    let status: Int32
    let diagnostic: String

    init(_ path: String, arguments: [String]) throws {
        let tool = Process()
        let errors = Pipe()
        tool.arguments = arguments
        tool.executableURL = URL(fileURLWithPath: path)
        tool.standardError = errors
        tool.standardOutput = FileHandle.nullDevice
        try tool.run()
        let log = errors.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()
        status = tool.terminationStatus
        diagnostic = String(decoding: log, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum LocalSignature {
    public static func isIntact(_ location: URL, includingNestedCode deep: Bool = false) -> Bool {
        isIntact(location, checking: deep ? kSecCSCheckNestedCode | kSecCSCheckAllArchitectures : 0)
    }

    static func isIntact(_ location: URL, checking nested: UInt32) -> Bool {
        var reference: SecStaticCode?
        let result = SecStaticCodeCreateWithPath(location as CFURL, [], &reference)
        guard result == noErr, let signed = reference else { return false }
        let policy = SecCSFlags(rawValue: nested | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(signed, policy, nil) == noErr
    }

    static func signLocally(_ items: [URL]) throws {
        let lock = NSLock()
        var problem: Error?
        DispatchQueue.concurrentPerform(iterations: items.count) { index in
            do { try signLocally(items[index]) } catch { lock.withLock { problem = problem ?? error } }
        }
        if let problem { throw problem }
    }

    public static func signLocally(_ item: URL) throws {
        let signing = try SystemTool("/usr/bin/codesign", arguments: ["--sign", "-", "--force", item.path])
        if signing.status != 0 { throw CloneBuildError.signingToolError(signing.status, signing.diagnostic) }
    }
}
