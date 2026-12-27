import AppKit
import ClonelyKit
import Combine

@MainActor
final class MenuPresenter: ObservableObject {
    static let shared = MenuPresenter()

    @Published private(set) var isOpen = false
    private(set) var panels: [MenuPanel] = []
    private weak var host: NSWindow?
    private var monitors: [Any] = []
    private var subscriptions = Set<AnyCancellable>()
    private var pending: Task<Void, Never>?
    private var typed = ""
    private var typedAt = Date.distantPast
    private var lastPointerX: CGFloat = 0

    func open(_ entries: [MenuEntry], label: String, placement: MenuPlacement, from window: NSWindow, highlightsFirst: Bool) {
        close()
        host = window
        show(entries, label: label, placement: placement, parentRow: nil)
        isOpen = true
        startWatching(window)
        if highlightsFirst { move(.first) }
        if let list = panels.first?.contentView { NSAccessibility.post(element: list, notification: .created) }
    }

    func close() {
        pending?.cancel()
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        subscriptions = []
        typed = ""
        trim(to: 0)
        if isOpen { isOpen = false }
    }

    func isShowingSubmenu(of index: Int, depth: Int) -> Bool {
        panels.indices.contains(depth + 1) && panels[depth + 1].parentRow == index
    }

    func choose(_ index: Int, depth: Int) {
        guard panels.indices.contains(depth), panels[depth].entries[index].isEnabled else { return }
        let entry = panels[depth].entries[index]
        if entry.submenu != nil { return openSubmenu(of: index, depth: depth, highlightsFirst: false) }
        close()
        DispatchQueue.main.async { entry.perform() }
    }

    func pointerMoved(over entry: MenuEntry, at index: Int, depth: Int) {
        let x = NSEvent.mouseLocation.x
        let isHeadingForSubmenu = panels.indices.contains(depth + 1)
            && (panels[depth + 1].frame.minX > panels[depth].frame.minX ? x > lastPointerX : x < lastPointerX)
        lastPointerX = x
        if depth > 0 { panels[depth - 1].highlighted = panels[depth].parentRow }
        guard panels[depth].highlighted != index || entry.submenu != nil && !isShowingSubmenu(of: index, depth: depth) else {
            pending?.cancel()
            return
        }
        if isHeadingForSubmenu {
            after(0.3) { [weak self] in self?.point(at: index, depth: depth) }
        } else {
            pending?.cancel()
            point(at: index, depth: depth)
        }
    }

    func pointerLeft(_ index: Int, depth: Int) {
        guard panels.indices.contains(depth), panels[depth].highlighted == index, !isShowingSubmenu(of: index, depth: depth) else { return }
        pending?.cancel()
        panels[depth].highlighted = nil
    }

    private func point(at index: Int, depth: Int) {
        guard panels.indices.contains(depth) else { return }
        let entry = panels[depth].entries[index]
        highlight(entry.isEnabled ? index : nil, depth: depth)
        if entry.isEnabled, entry.submenu != nil {
            after(0.15) { [weak self] in self?.openSubmenu(of: index, depth: depth, highlightsFirst: false) }
        }
    }

    private func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { action() }
        }
    }

    private func highlight(_ index: Int?, depth: Int) {
        if panels.indices.contains(depth + 1), panels[depth + 1].parentRow != index { trim(to: depth + 1) }
        panels[depth].highlighted = index
    }

    private func openSubmenu(of index: Int, depth: Int, highlightsFirst: Bool) {
        guard panels.indices.contains(depth), let entries = panels[depth].entries[index].submenu else { return }
        pending?.cancel()
        panels[depth].highlighted = index
        if !isShowingSubmenu(of: index, depth: depth) {
            trim(to: depth + 1)
            show(entries, label: panels[depth].entries[index].title, placement: .beside(panels[depth].screenFrame(ofRow: index)), parentRow: index)
        }
        if highlightsFirst { move(.first, depth: depth + 1) }
    }

    private func show(_ entries: [MenuEntry], label: String, placement: MenuPlacement, parentRow: Int?) {
        guard let owner = panels.last ?? host else { return }
        let panel = MenuPanel(entries, label: label, level: panels.count, parentRow: parentRow, presenter: self)
        let anchor: CGPoint
        switch placement {
        case .below(let frame), .beside(let frame): anchor = CGPoint(x: frame.midX, y: frame.midY)
        case .at(let point): anchor = point
        }
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? owner.screen ?? NSScreen.main
        panel.appearance = host?.effectiveAppearance
        panel.setFrame(placement.frame(for: panel.frame.size, on: screen?.visibleFrame ?? .infinite), display: true)
        panels.append(panel)
        owner.addChildWindow(panel, ordered: .above)
        guard !ConfigStore.shared.reducesMotion, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.1
            panel.animator().alphaValue = 1
        }
    }

    private func trim(to count: Int) {
        while panels.count > count {
            let panel = panels.removeLast()
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
    }

    private func startWatching(_ window: NSWindow) {
        let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let inside = NSEvent.addLocalMonitorForEvents(matching: presses.union([.scrollWheel, .keyDown])) { [weak self] event in
            MainActor.assumeIsolated { self?.receives(event) == true } ? nil : event
        }
        let outside = NSEvent.addGlobalMonitorForEvents(matching: presses) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        monitors = [inside, outside].compactMap { $0 }
        let center = NotificationCenter.default
        let changes = [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.willCloseNotification, NSWindow.didResignKeyNotification]
            .map { center.publisher(for: $0, object: window) }
        Publishers.MergeMany(changes + [center.publisher(for: NSApplication.didResignActiveNotification)])
            .sink { [weak self] _ in self?.close() }
            .store(in: &subscriptions)
    }

    private func receives(_ event: NSEvent) -> Bool {
        if event.type == .keyDown { return pressed(event) }
        if let panel = event.window as? MenuPanel, panels.contains(panel) { return false }
        close()
        return event.type == .leftMouseDown || event.type == .otherMouseDown
    }

    private var activeDepth: Int { panels.lastIndex { $0.highlighted != nil } ?? panels.count - 1 }

    private func pressed(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        if modifiers == [.control, .option] { return false }
        guard modifiers.isEmpty else {
            close()
            return false
        }
        let depth = activeDepth
        switch event.keyCode {
        case 125: move(.next)
        case 126: move(.previous)
        case 115, 116: move(.first)
        case 119, 121: move(.last)
        case 124: if let index = panels[depth].highlighted { openSubmenu(of: index, depth: depth, highlightsFirst: true) }
        case 123: if depth > 0 { step(outTo: depth - 1) }
        case 53: if panels.count > 1 { step(outTo: panels.count - 2) } else { close() }
        case 48: close()
        case 36, 76: activate(depth)
        case 49 where typed.isEmpty || Date().timeIntervalSince(typedAt) > 1: activate(depth)
        default: type(event.charactersIgnoringModifiers ?? "", depth: depth)
        }
        return true
    }

    private func activate(_ depth: Int) {
        guard let index = panels[depth].highlighted else { return }
        if panels[depth].entries[index].submenu != nil {
            openSubmenu(of: index, depth: depth, highlightsFirst: true)
        } else {
            choose(index, depth: depth)
        }
    }

    private func step(outTo depth: Int) {
        pending?.cancel()
        trim(to: depth + 1)
        announce(depth)
    }

    private func move(_ direction: MenuNavigation.Move, depth: Int? = nil) {
        pending?.cancel()
        let depth = depth ?? activeDepth
        highlight(panels[depth].navigation.index(from: panels[depth].highlighted, moving: direction), depth: depth)
        announce(depth)
    }

    private func type(_ characters: String, depth: Int) {
        guard !characters.isEmpty, characters.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700 }) else { return }
        typed = Date().timeIntervalSince(typedAt) > 1 ? characters : typed + characters
        typedAt = Date()
        guard let index = panels[depth].navigation.index(matching: typed, from: panels[depth].highlighted) else { return }
        highlight(index, depth: depth)
        announce(depth)
    }

    private func announce(_ depth: Int) {
        guard let index = panels[depth].highlighted else { return }
        let entry = panels[depth].entries[index]
        let words = [entry.title, entry.isSelected ? "selected" : nil, entry.submenu == nil ? nil : "submenu"].compactMap { $0 }
        NSAccessibility.post(element: panels[depth].rows[index], notification: .focusedUIElementChanged)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: words.joined(separator: ", "), .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}
