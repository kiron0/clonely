import SwiftUI
import ClonelyUI
import ClonelyKit

enum CloneUpdateStatus: Equatable {
    case refreshing, incomplete, finished
    case awaitingClosure([String])

    var guidance: String {
        switch self {
        case .finished: return "All your clones are up to date."
        case .incomplete: return "Some clones couldn’t be updated. You can still open them as usual."
        case .refreshing: return "Updating your clones…"
        case let .awaitingClosure(titles):
            return "Quit \(Changelog.joinedTitles(titles)) and return to Clonely to finish the update."
        }
    }
}

struct ChangeList: View {
    let changes: [ChangelogEntry.ChangeItem]

    var body: some View {
        ForEach(changes.indices, id: \.self) { index in
            VStack(alignment: .leading, spacing: 2) {
                Text(changes[index].title).font(Typeface.strong()).foregroundStyle(Palette.text)
                Text(changes[index].detail).font(Typeface.body(.small)).foregroundStyle(Palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 14)
            .overlay(alignment: .topLeading) {
                Circle().fill(Palette.accent).frame(width: 6, height: 6).padding(.top, 6)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct ChangelogView: View {
    let notes: ChangelogEntry
    let status: CloneUpdateStatus?
    let needsKeychainAdvice: Bool
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text("What’s new in Clonely \(notes.version)").heading(.dialog)
            } icon: {
                Image("Logo").resizable().frame(width: 44, height: 44)
            }
            .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ChangeList(changes: notes.changes)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 360)
            .fixedSize(horizontal: false, vertical: true)
            if let progress = status { updateSummary(progress) }
            controls
        }
        .padding(24)
        .frame(width: 480)
    }

    private var controls: some View {
        HStack {
            Link("All release notes", destination: ClonelyConfig.changelogURL)
                .buttonStyle(PillButtonStyle(kind: .quiet))
                .padding(.leading, -16)
            Spacer()
            Button("Continue", action: dismiss)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(PillButtonStyle(kind: .primary))
        }
    }

    private func updateSummary(_ progress: CloneUpdateStatus) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your clones").foregroundStyle(Palette.text).font(Typeface.strong())
            HStack(spacing: 6) {
                if progress == .refreshing { Spinner() }
                Text(progress.guidance)
            }
            if needsKeychainAdvice {
                Text("If macOS asks for your password to let a Claude clone read “Claude Safe Storage”, choose **Always Allow**.")
            }
        }
        .foregroundStyle(Palette.muted)
        .font(Typeface.body(.small))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 10))
    }
}
