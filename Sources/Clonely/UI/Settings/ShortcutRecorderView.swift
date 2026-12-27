import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct ShortcutRecorderView: View {
    @Binding var shortcut: Shortcut?
    @EnvironmentObject private var preferences: ConfigStore
    @State private var monitor: Any?
    @State private var problem: String?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack(spacing: 8) {
                if shortcut != nil, !isRecording {
                    Button("Clear") { shortcut = nil }
                        .buttonStyle(PillButtonStyle(kind: .quiet, isCompact: true))
                }
                Button(isRecording ? "Press keys\u{2026}" : shortcut?.label ?? "Record", action: toggle)
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                    .accessibilityLabel(shortcut.map { "Shortcut \($0.label). Change" } ?? "Record a shortcut")
            }
            if let problem {
                Text(problem).font(Typeface.body(.caption)).foregroundStyle(Palette.danger).multilineTextAlignment(.trailing)
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func toggle() {
        guard !isRecording else { return stop() }
        problem = nil
        preferences.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            record(event)
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        guard event.keyCode != 53 else { return stop() }
        guard let key = Self.name(of: event) else { return }
        let candidate = Shortcut(keyCode: Int(event.keyCode), modifiers: .init(event.modifierFlags), key: key)
        problem = candidate.problem
        if problem == nil {
            shortcut = candidate
            stop()
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        preferences.isRecordingShortcut = false
    }

    private static func name(of event: NSEvent) -> String? {
        let named: [UInt16: String] = [
            49: "Space", 36: "\u{21A9}", 48: "\u{21E5}", 51: "\u{232B}", 123: "\u{2190}", 124: "\u{2192}", 125: "\u{2193}", 126: "\u{2191}",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        if let name = named[event.keyCode] { return name }
        guard let key = event.characters(byApplyingModifiers: []), key.count == 1,
              key.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return key
    }
}
