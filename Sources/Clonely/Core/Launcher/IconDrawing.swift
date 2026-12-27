import AppKit
import ClonelyKit

enum IconDrawing {
    private static let invocationFlag = "--clonely-icon"

    static func isInvocation(_ arguments: [String]) -> Bool {
        arguments.count == 4 && arguments[1] == invocationFlag
    }

    static func readSourceImage(_ app: URL) -> NSImage? {
        guard let launcher = Bundle.main.executableURL else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("clonely-icon-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let process = Process()
        process.executableURL = launcher
        process.arguments = [invocationFlag, app.path, file.path]
        process.environment = WorkspaceAgent.helperEnvironment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0, let data = try? Data(contentsOf: file) else { return nil }
        return NSImage(data: data)
    }

    @MainActor
    static func serveRequest() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let icon = ProfileArtwork.scaledArtwork(NSWorkspace.shared.icon(forFile: CommandLine.arguments[2]))
        guard let bitmap = icon.tiffRepresentation.flatMap(NSBitmapImageRep.init),
              let data = bitmap.representation(using: .png, properties: [:]),
              (try? data.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))) != nil else { exit(1) }
        exit(0)
    }
}
