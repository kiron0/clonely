import AppKit
import SwiftUI

package typealias EntryFilter = (_ proposed: String, _ original: String, _ selection: NSRange) -> String

package struct ClonelyTextField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String
    let isSecret: Bool
    let isCentered: Bool
    let startsFocused: Bool
    let focusRequests: Int
    let filter: EntryFilter?
    let onFocusChange: (Bool) -> Void
    let onSubmit: () -> Void

    package init(prompt: String, text: Binding<String>, isSecret: Bool = false, isCentered: Bool = false,
                 startsFocused: Bool = false, focusRequests: Int = 0, filter: EntryFilter? = nil,
                 onFocusChange: @escaping (Bool) -> Void = { _ in }, onSubmit: @escaping () -> Void = {}) {
        self.prompt = prompt
        _text = text
        self.isSecret = isSecret
        self.isCentered = isCentered
        self.startsFocused = startsFocused
        self.focusRequests = focusRequests
        self.filter = filter
        self.onFocusChange = onFocusChange
        self.onSubmit = onSubmit
    }

    package func makeNSView(context: Context) -> EntryView {
        let view = EntryView(prompt: prompt, isCentered: isCentered, filter: filter)
        view.startsFocused = startsFocused
        view.focusRequests = focusRequests
        view.setSecret(isSecret)
        return view
    }

    package func updateNSView(_ view: EntryView, context: Context) {
        view.onChange = { text = $0 }
        view.onFocusChange = onFocusChange
        view.onSubmit = onSubmit
        view.isEnabled = context.environment.isEnabled
        view.show(text)
        view.setSecret(isSecret)
        if view.focusRequests != focusRequests {
            view.focusRequests = focusRequests
            view.focus()
        }
    }

    package func sizeThatFits(_ proposal: ProposedViewSize, nsView: EntryView, context: Context) -> CGSize? {
        CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: 120, height: 20)).width,
               height: nsView.lineHeight)
    }
}

@MainActor
package final class EntryView: NSView, NSTextFieldDelegate {
    private let plain = PlainEntry()
    private let secret = SecretEntry()
    private var active: NSTextField
    private var isSwitching = false
    private var reportsFocus = false

    var startsFocused = false
    var focusRequests = 0
    var onChange: (String) -> Void = { _ in }
    var onFocusChange: (Bool) -> Void = { _ in }
    var onSubmit: () -> Void = {}

    var isEnabled = true {
        didSet {
            plain.isEnabled = isEnabled
            secret.isEnabled = isEnabled
        }
    }

    var lineHeight: CGFloat { ceil(plain.intrinsicContentSize.height) }

    init(prompt: String, isCentered: Bool, filter: EntryFilter?) {
        active = plain
        super.init(frame: .zero)
        plain.onFocus = { [weak self] in self?.focusBegan() }
        secret.onFocus = { [weak self] in self?.focusBegan() }
        for field in [plain, secret] as [NSTextField] {
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = Typeface.entryFont
            field.textColor = NSColor(Palette.text)
            field.alignment = isCentered ? .center : .natural
            field.cell?.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.placeholderAttributedString = NSAttributedString(
                string: prompt, attributes: [.font: Typeface.entryFont, .foregroundColor: NSColor(Palette.faint)])
            field.formatter = filter.map(EntryFormatter.init)
            field.delegate = self
            field.setAccessibilityLabel(prompt)
            addSubview(field)
        }
        secret.isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    package override func layout() {
        super.layout()
        let frame = NSRect(x: 0, y: (bounds.height - lineHeight) / 2, width: bounds.width, height: lineHeight)
        plain.frame = frame
        secret.frame = frame
    }

    package override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard startsFocused, window != nil else { return }
        startsFocused = false
        DispatchQueue.main.async { [weak self] in self?.focus() }
    }

    func focus() {
        guard active.currentEditor() == nil else { return }
        window?.makeFirstResponder(active)
    }

    func show(_ text: String) {
        if active.stringValue != text { active.stringValue = text }
    }

    func setSecret(_ isSecret: Bool) {
        let next: NSTextField = isSecret ? secret : plain
        guard next !== active else { return }
        let previous = active
        let selection = previous.currentEditor()?.selectedRange
        isSwitching = true
        next.stringValue = previous.stringValue
        next.isHidden = false
        active = next
        if let selection {
            window?.makeFirstResponder(next)
            next.currentEditor()?.selectedRange = selection
        }
        previous.isHidden = true
        isSwitching = false
    }

    private func focusBegan() {
        guard !isSwitching, !reportsFocus else { return }
        reportsFocus = true
        DispatchQueue.main.async { [weak self] in self?.onFocusChange(true) }
    }

    package func controlTextDidEndEditing(_ notification: Notification) {
        guard !isSwitching, reportsFocus else { return }
        reportsFocus = false
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.reportsFocus else { return }
            self.onFocusChange(false)
        }
    }

    package func controlTextDidChange(_ notification: Notification) {
        onChange(active.stringValue)
    }

    package func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.insertNewline(_:)) else { return false }
        onSubmit()
        return true
    }
}

private final class PlainEntry: NSTextField {
    var onFocus: () -> Void = {}

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus() }
        return accepted
    }
}

private final class SecretEntry: NSSecureTextField {
    var onFocus: () -> Void = {}

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus() }
        return accepted
    }
}

private final class EntryFormatter: Formatter {
    private let filter: EntryFilter

    init(filter: @escaping EntryFilter) {
        self.filter = filter
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func string(for object: Any?) -> String? { object as? String }

    override func getObjectValue(_ object: AutoreleasingUnsafeMutablePointer<AnyObject?>?, for string: String,
                                 errorDescription error: AutoreleasingUnsafeMutablePointer<NSString?>?) -> Bool {
        object?.pointee = string as NSString
        return true
    }

    override func isPartialStringValid(_ partial: AutoreleasingUnsafeMutablePointer<NSString>,
                                       proposedSelectedRange selection: NSRangePointer?, originalString original: String,
                                       originalSelectedRange: NSRange,
                                       errorDescription error: AutoreleasingUnsafeMutablePointer<NSString?>?) -> Bool {
        let proposed = partial.pointee as String
        let accepted = filter(proposed, original, originalSelectedRange)
        if accepted == proposed { return true }
        partial.pointee = accepted as NSString
        selection?.pointee = NSRange(location: (accepted as NSString).length, length: 0)
        return false
    }
}
