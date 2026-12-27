import AppKit
import ClonelyKit
import ClonelyUI
import SwiftUI

struct UpdateBannerView: View {
    @EnvironmentObject private var releaseMonitor: ReleaseMonitor
    @State private var copied = false

    var body: some View {
        if let update = releaseMonitor.offer {
            HStack(spacing: 8) {
                Text("Clonely \(update.version) is available")
                    .font(Typeface.medium())
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(copied ? "Copied" : "Copy update command", action: copyCommand)
                    .buttonStyle(PillButtonStyle(kind: .quiet, isCompact: true))
                    .help("Paste it in Terminal to update in place")
                Button("Download") { NSWorkspace.shared.open(update.url) }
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

    private func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ClonelyConfig.installCommand, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copied = false
        }
    }
}
