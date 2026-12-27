import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

@MainActor
final class MenuPanel: NSPanel {
    let entries: [MenuEntry]
    let rows: [MenuRowView]
    let parentRow: Int?
    let navigation: MenuNavigation

    var highlighted: Int? {
        didSet {
            guard oldValue != highlighted else { return }
            for (index, row) in rows.enumerated() { row.isHighlighted = index == highlighted }
        }
    }

    init(_ entries: [MenuEntry], label: String, level depth: Int, parentRow: Int?, presenter: MenuPresenter) {
        self.entries = entries
        self.parentRow = parentRow
        navigation = MenuNavigation(titles: entries.map { $0.isEnabled ? $0.title : nil })
        let showsMarks = entries.contains { if case .choice = $0.role { return true } else { return false } }
        rows = entries.enumerated().map { index, entry in
            MenuRowView(entry, showsMarks: showsMarks, depth: depth, index: index, presenter: presenter)
        }
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let list = MenuListView(rows: rows, label: label, presenter: presenter)
        contentView = list
        setContentSize(list.fittingMenuSize)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func screenFrame(ofRow index: Int) -> CGRect { convertToScreen(rows[index].convert(rows[index].bounds, to: nil)) }
}

@MainActor
private final class MenuListView: NSView {
    private static let inset: CGFloat = 6
    private let rows: [MenuRowView]
    private weak var presenter: MenuPresenter?

    init(rows: [MenuRowView], label: String, presenter: MenuPresenter) {
        self.rows = rows
        self.presenter = presenter
        super.init(frame: .zero)
        rows.forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.menu)
        setAccessibilityLabel(label)
        setAccessibilityChildren(rows.filter { !$0.entry.isDivider })
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    var fittingMenuSize: CGSize {
        let width = min(320, max(180, rows.map(\.fittingWidth).max() ?? 0))
        return CGSize(width: ceil(width) + Self.inset * 2, height: rows.map(\.height).reduce(0, +) + Self.inset * 2)
    }

    override func layout() {
        super.layout()
        var y = Self.inset
        for row in rows {
            row.frame = NSRect(x: Self.inset, y: y, width: bounds.width - Self.inset * 2, height: row.height)
            y += row.height
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        NSColor(Palette.sheet).setFill()
        shape.fill()
        NSColor(Palette.border).setStroke()
        shape.stroke()
    }

    override func accessibilityPerformCancel() -> Bool {
        presenter?.close()
        return true
    }
}

@MainActor
final class MenuRowView: NSView {
    let entry: MenuEntry
    private let showsMarks: Bool
    private let depth: Int
    private let index: Int
    private weak var presenter: MenuPresenter?
    private let content: NSHostingView<MenuRowContent>?

    var isHighlighted = false {
        didSet { content?.rootView = MenuRowContent(entry: entry, showsMarks: showsMarks, isHighlighted: isHighlighted) }
    }

    init(_ entry: MenuEntry, showsMarks: Bool, depth: Int, index: Int, presenter: MenuPresenter) {
        self.entry = entry
        self.showsMarks = showsMarks
        self.depth = depth
        self.index = index
        self.presenter = presenter
        content = entry.isDivider ? nil : NSHostingView(rootView: MenuRowContent(entry: entry, showsMarks: showsMarks, isHighlighted: false))
        super.init(frame: .zero)
        guard let content else { return }
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(entry.title)
        setAccessibilityEnabled(entry.isEnabled)
        setAccessibilityChildren([])
        if entry.isSelected { setAccessibilityValue("Selected") }
        if entry.submenu != nil { setAccessibilityHelp("Opens a submenu") }
    }

    required init?(coder: NSCoder) { nil }

    var height: CGFloat { entry.isDivider ? 9 : 32 }
    var fittingWidth: CGFloat { content?.fittingSize.width ?? 0 }

    override func draw(_ dirtyRect: NSRect) {
        guard entry.isDivider else { return }
        NSColor(Palette.border).setFill()
        NSRect(x: 10, y: 4, width: bounds.width - 20, height: 1).fill(using: .sourceOver)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { presenter?.pointerMoved(over: entry, at: index, depth: depth) }
    override func mouseMoved(with event: NSEvent) { presenter?.pointerMoved(over: entry, at: index, depth: depth) }
    override func mouseExited(with event: NSEvent) { presenter?.pointerLeft(index, depth: depth) }
    override func mouseDown(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        presenter?.choose(index, depth: depth)
    }

    override func isAccessibilitySelected() -> Bool { isHighlighted }
    override func isAccessibilityExpanded() -> Bool { entry.submenu != nil && presenter?.isShowingSubmenu(of: index, depth: depth) == true }

    override func accessibilityPerformPress() -> Bool {
        guard entry.isEnabled else { return false }
        presenter?.choose(index, depth: depth)
        return true
    }
}
