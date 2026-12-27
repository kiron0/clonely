import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct FileIcon: View {
    @ObservedObject private var icons = AppIconStore.shared
    let path: String
    let size: CGFloat

    var body: some View {
        Image(nsImage: icons.icon(for: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .heading(.page)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(Typeface.body())
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { actions }
        }
    }
}

struct CardTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .heading(.title)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: 28)
    }
}

struct Badge: View {
    enum Tone { case live, notice }

    let text: String
    let tone: Tone

    var body: some View {
        Text(text)
            .font(Typeface.medium(.caption))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(tone == .live ? Palette.accent : Palette.warning)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tone == .live ? Palette.accentSoft : Palette.warningSoft) }
    }
}

struct InputField<Leading: View>: View {
    let prompt: String
    @Binding var text: String
    var startsFocused = false
    var secretIsShown: Binding<Bool>?
    var canBeCleared = false
    var onSubmit: () -> Void = {}
    @ViewBuilder let leading: Leading
    @State private var isFocused = false
    @State private var focusRequests = 0

    private var trailingInset: CGFloat { secretIsShown != nil || canBeCleared && !text.isEmpty ? 4 : 12 }

    var body: some View {
        HStack(spacing: 8) {
            leading.foregroundStyle(Palette.faint)
            ClonelyTextField(prompt: prompt, text: $text, isSecret: secretIsShown?.wrappedValue == false,
                       startsFocused: startsFocused, focusRequests: focusRequests,
                       onFocusChange: { isFocused = $0 }, onSubmit: onSubmit)
            if let secretIsShown {
                iconButton(secretIsShown.wrappedValue ? "Hide password" : "Show password",
                           secretIsShown.wrappedValue ? .eyeOff : .eye) { secretIsShown.wrappedValue.toggle() }
            } else if canBeCleared, !text.isEmpty {
                iconButton("Clear", .close) {
                    text = ""
                    focusRequests += 1
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, trailingInset)
        .frame(height: 36)
        .modifier(EntryFrame(isFocused: isFocused) { focusRequests += 1 })
    }

    private func iconButton(_ title: String, _ glyph: ClonelyGlyph.Name, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { ClonelyGlyph(name: glyph, size: 16) }
        }
        .buttonStyle(IconButtonStyle())
        .frame(width: 28, height: 28)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct LetterField: View {
    @Binding var letter: String
    @State private var isFocused = false
    @State private var focusRequests = 0

    var body: some View {
        ClonelyTextField(prompt: "", text: $letter, isCentered: true, focusRequests: focusRequests,
                   filter: CloneNaming.badgeLetter(typing:over:at:), onFocusChange: { isFocused = $0 })
            .padding(.horizontal, 8)
            .frame(width: 44, height: 36)
            .modifier(EntryFrame(isFocused: isFocused) { focusRequests += 1 })
            .accessibilityLabel("Badge letter")
    }
}

private struct EntryFrame: ViewModifier {
    let isFocused: Bool
    let focus: () -> Void

    func body(content: Content) -> some View {
        content
            .background { Capsule().fill(Palette.surface).onTapGesture(perform: focus) }
            .overlay {
                Capsule().strokeBorder(isFocused ? Palette.accent : Palette.border, lineWidth: isFocused ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
    }
}

struct NameProblem: View {
    @EnvironmentObject private var state: MainViewModel
    let name: String
    var current: String?

    var body: some View {
        if let problem = state.problem(withName: name, current: current) {
            Text(problem)
                .font(Typeface.body(.small))
                .foregroundStyle(Palette.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? (rows.map(\.width).max() ?? 0), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
        var y: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                let last = rows[rows.count - 1]
                rows.append(Row(indices: [index], width: size.width, height: size.height, y: last.y + last.height + spacing))
            } else {
                rows[rows.count - 1].indices.append(index)
                rows[rows.count - 1].width = needed
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            }
        }
        return rows
    }
}

extension MainViewModel {
    func menu(for clone: Clone, showWindow: @escaping () -> Void = {}) -> [MenuEntry] {
        let isOpen = running.contains(clone.profileKey)
        var entries: [MenuEntry] = [.action(isOpen ? "Show" : "Open") { self.openProfile(clone) }]
        if isOpen { entries.append(.action("Quit") { Task { await self.closeProfile(clone) } }) }
        entries += [
            .action("Details") { showWindow(); self.open(.clone(clone.profileKey)) },
            .divider,
            .action("Show in Finder") { self.revealApp(clone) },
            .action("Show data folder") { self.showProfileInFinder(clone) },
        ]
        if !clone.linkSchemes.isEmpty {
            entries.append(.submenu("Open sign-in links with", [
                .action(clone.name) { self.assignLinks(to: clone) },
                .action("Original \(clone.sourceTitle)") { self.restoreSourceLinks(clone) },
            ]))
        }
        return entries + [
            .divider,
            .action("Duplicate\u{2026}", isEnabled: !isProcessing) { showWindow(); self.requestDuplicate(clone) },
            .action("Back up\u{2026}", isEnabled: !isProcessing) { showWindow(); self.requestBackup(clone) },
            .divider,
            .action("Delete\u{2026}", isDanger: true, isEnabled: !isProcessing) { showWindow(); self.requestDelete(clone) },
        ]
    }
}

struct Spinner: View {
    var size: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.prefersStillness) private var prefersStillness

    var body: some View {
        let isStill = systemReducesMotion || prefersStillness
        TimelineView(.animation) { context in
            let turns = context.date.timeIntervalSinceReferenceDate / (isStill ? 2 : 0.9)
            let phase = turns - turns.rounded(.down)
            ZStack {
                Circle().stroke(Palette.borderStrong, lineWidth: 2)
                Circle().trim(from: 0, to: 0.3)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(isStill ? -90 : phase * 360))
                    .opacity(isStill ? 0.35 + 0.65 * abs(cos(phase * .pi)) : 1)
            }
        }
        .padding(1)
        .frame(width: size, height: size)
        .accessibilityRepresentation { ProgressView() }
    }
}

struct TileGrid: Layout {
    enum Columns {
        case fixed(Int)
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }

    let columns: Columns
    var spacing: CGFloat = 4

    private func measure(_ width: CGFloat) -> (count: Int, tile: CGFloat) {
        switch columns {
        case .fixed(let count):
            return (count, max(0, (width - spacing * CGFloat(count - 1)) / CGFloat(count)))
        case .adaptive(let minimum, let maximum):
            let count = max(1, Int((width + spacing) / (minimum + spacing)))
            return (count, max(0, min(maximum, (width - spacing * CGFloat(count - 1)) / CGFloat(count))))
        }
    }

    private func rowHeights(_ subviews: Subviews, count: Int, tile: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: count).map { start in
            subviews[start..<min(start + count, subviews.count)]
                .map { $0.sizeThatFits(ProposedViewSize(width: tile, height: nil)).height }.max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 0)).width
        let (count, tile) = measure(width)
        let heights = rowHeights(subviews, count: count, tile: tile)
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (count, tile) = measure(bounds.width)
        var y = bounds.minY
        for (row, height) in rowHeights(subviews, count: count, tile: tile).enumerated() {
            for column in 0..<count where row * count + column < subviews.count {
                subviews[row * count + column].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (tile + spacing), y: y),
                    proposal: ProposedViewSize(width: tile, height: height))
            }
            y += height + spacing
        }
    }
}
