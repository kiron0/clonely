import AppKit
import SwiftUI

package struct DialogAction: Identifiable {
    package enum Role { case confirm, cancel, other }

    package let id = UUID()
    let title: String
    let kind: PillButtonStyle.Kind
    let role: Role
    let perform: () -> Void

    package init(_ title: String, kind: PillButtonStyle.Kind = .secondary, role: Role = .other, perform: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.role = role
        self.perform = perform
    }
}

package struct ClonelyDialog: View {
    package static let width: CGFloat = 420

    let icon: NSImage?
    let title: String
    let message: String
    let detail: AnyView?
    let actions: [DialogAction]

    package init(icon: NSImage? = nil, title: String, message: String, detail: AnyView? = nil, actions: [DialogAction]) {
        self.icon = icon
        self.title = title
        self.message = message
        self.detail = detail
        self.actions = actions
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                symbol
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .heading(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(Typeface.body(.body))
                        .lineSpacing(2)
                        .foregroundStyle(Palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            detail
            if actions.count > 2 {
                VStack(spacing: 8) { buttons(fillsWidth: true) }
            } else {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    buttons(fillsWidth: false)
                }
            }
        }
        .padding(24)
        .frame(width: Self.width)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private var symbol: some View {
        if let icon {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 48, height: 48).accessibilityHidden(true)
        } else {
            ClonelyGlyph(name: .warning, size: 24)
                .foregroundStyle(Palette.warning)
                .frame(width: 44, height: 44)
                .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.warningSoft) }
        }
    }

    private func buttons(fillsWidth: Bool) -> some View {
        ForEach(actions) { action in
            let button = Button(action.title, action: action.perform)
                .buttonStyle(PillButtonStyle(kind: action.kind, fillsWidth: fillsWidth))
            switch action.role {
            case .confirm: button.keyboardShortcut(.defaultAction)
            case .cancel: button.keyboardShortcut(.cancelAction)
            case .other: button
            }
        }
    }
}

private struct DialogSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        content
            .background { shape.fill(Palette.sheet) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Palette.border) }
            .shadow(color: .black.opacity(0.18), radius: 24, y: 8)
    }
}

extension View {
    package func dialogSurface() -> some View { modifier(DialogSurface()) }
}

extension View {
    fileprivate func onSizeChange(_ report: @escaping (CGSize) -> Void) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { report(geometry.size) }
                    .onChange(of: geometry.size) { report($0) }
            }
        }
    }
}

private struct DialogHeightKey: EnvironmentKey {
    static let defaultValue = CGFloat.infinity
}

extension EnvironmentValues {
    package var dialogHeight: CGFloat {
        get { self[DialogHeightKey.self] }
        set { self[DialogHeightKey.self] = newValue }
    }
}

package enum FormMark: Hashable { case problem, result }

package struct FormDialog<Content: View, Footer: View>: View {
    private static var footerHeight: CGFloat { 84 }

    let problem: String?
    let result: String?
    let content: Content
    let footer: Footer
    @Environment(\.dialogHeight) private var dialogHeight
    @State private var contentSize = CGSize.zero

    package init(revealing problem: String?, result: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.problem = problem
        self.result = result
        self.content = content()
        self.footer = footer()
    }

    package var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroller in
                ScrollView {
                    content
                        .padding([.horizontal, .top], 24)
                        .padding(.bottom, 12)
                        .onSizeChange { contentSize = $0 }
                }
                .onChange(of: problem) { shown in
                    guard shown != nil else { return }
                    DispatchQueue.main.async { scroller.scrollTo(FormMark.problem, anchor: .bottom) }
                }
                .onChange(of: result) { shown in
                    guard shown != nil else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { scroller.scrollTo(FormMark.result) }
                }
            }
            .frame(height: min(contentSize.height, max(0, dialogHeight - Self.footerHeight)))
            Rectangle().fill(Palette.border).frame(height: 1)
            footer
                .padding(.horizontal, 24)
                .frame(height: Self.footerHeight - 1)
        }
    }
}

package struct DialogLayer<Card: View>: View {
    let card: Card
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.prefersStillness) private var prefersStillness
    @State private var isShown = false
    @State private var cardSize = CGSize.zero

    package init(@ViewBuilder card: () -> Card) { self.card = card() }

    package var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(isShown ? 0.38 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .accessibilityHidden(true)
                ScrollView {
                    card.onSizeChange { cardSize = $0 }
                }
                .environment(\.dialogHeight, max(0, geometry.size.height - 40))
                .frame(width: cardSize.width == 0 ? nil : cardSize.width,
                       height: min(cardSize.height, max(0, geometry.size.height - 40)))
                .dialogSurface()
                .scaleEffect(isShown || systemReducesMotion || prefersStillness ? 1 : 0.97)
                .opacity(isShown ? 1 : 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.16)) { isShown = true } }
    }
}
