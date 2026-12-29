import ClonelyKit
import ClonelyUI
import SwiftUI

struct UpdateBannerView: View {
    @EnvironmentObject private var state: MainViewModel
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    @EnvironmentObject private var updateSession: UpdateSession

    var body: some View {
        if let update = releaseMonitor.offer {
            HStack(spacing: 8) {
                let isReady = updateSession.isReady(for: update)
                Text(isReady ? "Clonely \(update.version) is ready to install" : "Clonely \(update.version) is available")
                    .font(Typeface.medium())
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(isReady ? "Restart and update" : "Update") {
                    if isReady { state.restart(with: updateSession) } else { state.presentUpdate(from: releaseMonitor) }
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                Button { releaseMonitor.hideOffer() } label: { Label { Text("Dismiss") } icon: { ClonelyGlyph(name: .close, size: 16) } }
                    .buttonStyle(IconButtonStyle())
                    .help("Hide until the next version")
                    .accessibilityLabel("Dismiss")
            }
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .card()
        }
    }
}
