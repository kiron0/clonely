import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct LauncherDialog: Codable {
    enum Answer: Int32 {
        case primary = 10
        case secondary = 11
        case unanswered = 12
    }

    let title: String
    let message: String
    let primary: String
    var secondary: String?
    var iconPath: String?
    var timeout: TimeInterval?

    private static let invocationFlag = "--clonely-dialog"

    static func isInvocation(_ arguments: [String]) -> Bool {
        arguments.count == 3 && arguments[1] == invocationFlag
    }

    func ask() -> Answer {
        guard let launcher = Bundle.main.executableURL, let request = try? JSONEncoder().encode(self) else { return .unanswered }
        let process = Process()
        process.executableURL = launcher
        process.arguments = [Self.invocationFlag, request.base64EncodedString()]
        process.environment = WorkspaceAgent.helperEnvironment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return .unanswered }
        process.waitUntilExit()
        return Answer(rawValue: process.terminationStatus) ?? .unanswered
    }

    @MainActor
    static func serveRequest() -> Never {
        guard let data = Data(base64Encoded: CommandLine.arguments[2]),
              let dialog = try? JSONDecoder().decode(LauncherDialog.self, from: data) else { exit(Answer.unanswered.rawValue) }
        Typeface.register(from: CloneBuilder.fontsFolder(in: Bundle.main.bundleURL))
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = ThemeChoice.saved(in: UserDefaults(suiteName: SharedPreferences.domain), key: SharedPreferences.theme).appearance
        let panel = DialogPanel(dialog: dialog)
        if let timeout = dialog.timeout {
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { exit(Answer.unanswered.rawValue) }
        }
        app.activate(ignoringOtherApps: true)
        panel.present()
        app.run()
        exit(Answer.unanswered.rawValue)
    }

    fileprivate var actions: [DialogAction] {
        var actions = [DialogAction(primary, kind: .primary, role: .confirm) { exit(Answer.primary.rawValue) }]
        if let secondary {
            actions.insert(DialogAction(secondary, kind: .quiet, role: .cancel) { exit(Answer.secondary.rawValue) }, at: 0)
        }
        return actions
    }
}

private final class DialogPanel: NSPanel {
    init(dialog: LauncherDialog) {
        super.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        let icon = dialog.iconPath.flatMap { NSImage(contentsOfFile: $0) }
        let card = ClonelyDialog(icon: icon, title: dialog.title, message: dialog.message, actions: dialog.actions)
            .fixedSize(horizontal: false, vertical: true)
            .dialogSurface()
            .padding(44)
        let hosting = NSHostingView(rootView: card)
        contentView = hosting
        setContentSize(hosting.fittingSize)
        title = dialog.title
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }

    func present() {
        center()
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}
