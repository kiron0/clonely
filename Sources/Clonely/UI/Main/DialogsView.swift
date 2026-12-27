import ClonelyKit
import ClonelyUI
import SwiftUI

struct DialogsView: View {
    @EnvironmentObject private var state: MainViewModel

    var body: some View {
        ZStack {
            task.disabled(!state.notices.isEmpty).environment(\.isBehindDialog, !state.notices.isEmpty)
            if let notice = state.notices.first {
                DialogLayer {
                    ClonelyDialog(icon: notice.iconPath.map(AppIconStore.shared.icon), title: notice.title, message: notice.message,
                               actions: [DialogAction("OK", kind: .primary, role: .confirm) { state.dismissNotice() }])
                }
                .id(notice.id)
            }
        }
    }

    @ViewBuilder
    private var task: some View {
        if let notes = state.presentedRelease {
            DialogLayer {
                ChangelogView(notes: notes, status: state.cloneUpdateStatus,
                              needsKeychainAdvice: state.needsKeychainAdvice) { state.presentedRelease = nil }
            }
        } else if let request = state.newCloneRequest {
            NewCloneLayer(request: request).id(request.id)
        } else if let clone = state.removalCandidate {
            DialogLayer { deletion(of: clone) }
        } else if let action = state.deferredOperation {
            DialogLayer { blocked(action) }
        } else if let transfer = state.transfer {
            DialogLayer { CloneTransferView(request: transfer) { state.transfer = nil } }.id(transfer.id)
        } else if state.showsUpdateCheck {
            DialogLayer { UpdateDialogView { state.showsUpdateCheck = false } }
        } else if let confirmation = state.confirmation {
            DialogLayer {
                ClonelyDialog(title: confirmation.title, message: confirmation.message, actions: [
                    DialogAction("Cancel", kind: .quiet, role: .cancel) { state.confirmation = nil },
                    DialogAction(confirmation.button, kind: .danger) {
                        state.confirmation = nil
                        confirmation.action()
                    },
                ])
            }
        }
    }

    private func deletion(of clone: Clone) -> some View {
        ClonelyDialog(
            icon: AppIconStore.shared.icon(for: clone.installedBundle.path),
            title: "Delete \(clone.name)?",
            message: "Its data holds the sign-in, settings and history. Everything you delete goes to the Trash. The original \(clone.sourceTitle) isn\u{2019}t affected.",
            actions: [
                DialogAction("Delete clone and data", kind: .danger) { finish(clone, removeProfile: true) },
                DialogAction("Delete clone, keep data for later") { finish(clone, removeProfile: false) },
                DialogAction("Cancel", kind: .quiet, role: .cancel) { state.removalCandidate = nil },
            ])
    }

    private func finish(_ clone: Clone, removeProfile: Bool) {
        state.removalCandidate = nil
        state.confirmRemoval(clone, removeProfile: removeProfile)
    }

    private func blocked(_ action: MainViewModel.PendingOperation) -> some View {
        let purpose: String
        switch action {
        case .reviseProfile: purpose = "before your changes can be saved"
        case .removeProfile: purpose = "before you can delete it"
        case .duplicate: purpose = "before you can duplicate it"
        case .backUp: purpose = "before you can back it up"
        }
        return ClonelyDialog(
            icon: AppIconStore.shared.icon(for: action.clone.installedBundle.path),
            title: "\(action.clone.name) is open",
            message: "It has to quit \(purpose). Save anything you\u{2019}re working on first.",
            actions: [
                DialogAction("Cancel", kind: .quiet, role: .cancel) { state.deferredOperation = nil },
                DialogAction("Quit and continue", kind: .primary, role: .confirm) {
                    state.deferredOperation = nil
                    Task { await state.resumeAfterExit(action) }
                },
            ])
    }
}

private struct NewCloneLayer: View {
    @EnvironmentObject private var state: MainViewModel
    let request: NewCloneRequest

    var body: some View {
        DialogLayer {
            NewCloneView(request: request) { state.newCloneRequest = nil }
        }
    }
}
