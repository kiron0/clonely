import AppKit
import ClonelyKit
import SwiftUI

@MainActor
private final class MenuAnchor {
    weak var view: NSView?

    func open(_ entries: [MenuEntry], label: String) {
        guard let view, let window = view.window else { return }
        let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
        MenuPresenter.shared.open(entries, label: label, placement: .below(frame), from: window,
                                  highlightsFirst: NSApp.currentEvent?.type == .keyDown)
    }
}

private struct AnchorReader: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }
}

struct MenuButton<Label: View, Style: ButtonStyle>: View {
    let title: String
    let style: Style
    let entries: () -> [MenuEntry]
    @ViewBuilder let label: Label
    @State private var anchor = MenuAnchor()

    var body: some View {
        Button { anchor.open(entries(), label: title) } label: { label }
            .buttonStyle(style)
            .background { AnchorReader(anchor: anchor) }
            .fixedSize()
            .accessibilityLabel(title)
            .accessibilityHint("Opens a menu")
    }
}

extension View {
    func clickMenu(_ label: String, entries: @escaping () -> [MenuEntry]) -> some View {
        modifier(ClickMenu(label: label, entries: entries))
    }
}

private struct ClickMenu: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    let label: String
    let entries: () -> [MenuEntry]
    @State private var anchor = MenuAnchor()

    func body(content: Content) -> some View {
        content
            .accessibilityAction(.showMenu) { if isEnabled { anchor.open(entries(), label: label) } }
            .overlay {
                ClickArea(anchor: anchor, isEnabled: isEnabled, label: label, entries: entries).accessibilityHidden(true)
            }
    }
}

private struct ClickArea: NSViewRepresentable {
    let anchor: MenuAnchor
    let isEnabled: Bool
    let label: String
    let entries: () -> [MenuEntry]

    func makeNSView(context: Context) -> ClickView {
        let view = ClickView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: ClickView, context: Context) {
        anchor.view = view
        view.isActive = isEnabled
        view.label = label
        view.entries = entries
    }
}

private final class ClickView: NSView {
    var isActive = true
    var label = ""
    var entries: () -> [MenuEntry] = { [] }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isActive, let event = NSApp.currentEvent, Self.asksForMenu(event) else { return nil }
        return super.hitTest(point)
    }

    private static func asksForMenu(_ event: NSEvent) -> Bool {
        event.type == .rightMouseDown || event.type == .leftMouseDown && event.modifierFlags.contains(.control)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) { open(event) }
    override func mouseDown(with event: NSEvent) { open(event) }

    private func open(_ event: NSEvent) {
        guard let window else { return }
        MenuPresenter.shared.open(entries(), label: label, placement: .at(window.convertPoint(toScreen: event.locationInWindow)),
                                  from: window, highlightsFirst: false)
    }
}
