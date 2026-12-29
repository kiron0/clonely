import AppKit
import ClonelyKit
import Combine
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let state: MainViewModel
    private let preferences: ConfigStore
    private let showWindow: () -> Void
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var anchor: NSPanel?
    private var previousApp: NSRunningApplication?
    private var subscriptions: Set<AnyCancellable> = []

    init(state: MainViewModel, preferences: ConfigStore, showWindow: @escaping () -> Void) {
        self.state = state
        self.preferences = preferences
        self.showWindow = showWindow
        super.init()
        preferences.$showsMenuBarItem
            .sink { [weak self] in self?.setVisible($0) }
            .store(in: &subscriptions)
        Publishers.CombineLatest(preferences.$showsRunningCount, state.$running)
            .sink { [weak self] showsCount, running in self?.setCount(showsCount ? running.count : 0) }
            .store(in: &subscriptions)
        MenuPresenter.shared.$isOpen
            .sink { [weak self] isOpen in self?.menuChanged(isOpen) }
            .store(in: &subscriptions)
    }

    private func menuChanged(_ isOpen: Bool) {
        popover?.behavior = isOpen ? .applicationDefined : .transient
        if !isOpen, !NSApp.isActive { closePanel() }
    }

    func togglePanel(from button: NSView? = nil) {
        if popover?.isShown == true { closePanel() } else { showPanel(from: button) }
    }

    private func setVisible(_ isVisible: Bool) {
        guard isVisible != (statusItem != nil) else { return }
        guard isVisible else {
            closePanel()
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = StatusItemGlyph.image()
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = "Clonely"
        statusItem = item
        setCount(preferences.showsRunningCount ? state.running.count : 0)
    }

    private func setCount(_ count: Int) {
        statusItem?.button?.title = count > 0 ? " \(count)" : ""
        statusItem?.button?.setAccessibilityLabel(count > 0 ? "Clonely, \(count) running" : "Clonely")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if preferences.iconClick == .overview {
            showWindow()
            state.open(.overview)
        } else {
            togglePanel(from: statusItem?.button)
        }
    }

    private func showPanel(from button: NSView?) {
        guard let origin = button ?? visibleButton ?? makeAnchor() else { return }
        state.reloadLibrary()
        let panel = MainPopoverView(close: { [weak self] in self?.closePanel() }, showWindow: showWindow)
            .environmentObject(state)
            .environmentObject(preferences)
        let host = NSHostingController(rootView: panel)
        host.sizingOptions = [.preferredContentSize]
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = !preferences.reducesMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.appearance = NSApp.effectiveAppearance
        if #available(macOS 14.0, *) { popover.hasFullSizeContent = true }
        popover.contentViewController = host
        popover.delegate = self
        self.popover = popover
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front == .current ? nil : front
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: origin.bounds, of: origin, preferredEdge: .minY)
        host.view.window?.makeKey()
    }

    private var visibleButton: NSView? {
        guard let button = statusItem?.button, let window = button.window,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) }),
              window.frame.midY > screen.visibleFrame.maxY - 1, window.occlusionState.contains(.visible) else { return nil }
        return button
    }

    private func makeAnchor() -> NSView? {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return nil }
        let area = screen.visibleFrame
        let panel = NSPanel(contentRect: CGRect(x: area.maxX - MainPopoverView.width / 2 - 24, y: area.maxY - 2, width: 2, height: 2),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .statusBar
        panel.orderFrontRegardless()
        anchor = panel
        return panel.contentView
    }

    private func closePanel() {
        popover?.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
        anchor?.orderOut(nil)
        anchor = nil
        let previous = previousApp
        previousApp = nil
        DispatchQueue.main.async {
            guard NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return }
            previous?.activate()
        }
    }

    private func showMenu() {
        closePanel()
        let menu = NSMenu()
        if let title = updateTitle {
            menu.addItem(entry(title, #selector(openUpdate)))
            menu.addItem(.separator())
        }
        menu.addItem(entry("Open Clonely", #selector(openOverview)))
        menu.addItem(entry("New Clone\u{2026}", #selector(newClone)))
        menu.addItem(entry("Settings\u{2026}", #selector(openSettings)))
        menu.addItem(.separator())
        for topic in HelpTopic.allCases {
            let item = entry(topic.menuTitle, #selector(openTopic))
            item.representedObject = topic
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Clonely", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private var updateTitle: String? {
        guard let version = ClonelyApp.releaseMonitor.offer?.version else { return nil }
        if ClonelyApp.updateSession.phase == .ready { return "Restart to Update to \(version)" }
        return ClonelyApp.updateSession.isLoading ? "Downloading Clonely \(version)\u{2026}" : "Update to Clonely \(version)\u{2026}"
    }

    @objc private func openUpdate() {
        showWindow()
        if ClonelyApp.updateSession.phase == .ready { state.restart(with: ClonelyApp.updateSession) } else { state.presentUpdate(from: ClonelyApp.releaseMonitor) }
    }

    @objc private func openOverview() {
        showWindow()
        state.open(.overview)
    }

    @objc private func newClone() {
        showWindow()
        state.requestNewClone()
    }

    @objc private func openTopic(_ item: NSMenuItem) {
        guard let topic = item.representedObject as? HelpTopic else { return }
        if topic.opensWindow { showWindow() }
        topic.open(in: state)
    }

    @objc private func openSettings() {
        showWindow()
        state.open(.settings(.general))
    }
}
