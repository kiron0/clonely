import ClonelyKit
import ClonelyUI
import SwiftUI

struct WelcomeView: View {
    @EnvironmentObject private var state: MainViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                UpdateBannerView()
                introduction
                appChoice
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topTrailing) { settingsButton }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image("Logo")
                .resizable()
                .frame(width: 56, height: 56)
                .padding(.leading, -5)
                .accessibilityHidden(true)
            Text("Run an app twice")
                .heading(.hero)
                .accessibilityAddTraits(.isHeader)
            Text("Clonely makes a second copy of an app with its own sign-in and settings, so two accounts can be open side by side. The original stays as it is.")
                .font(Typeface.body(.title))
                .lineSpacing(3)
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: 560, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var appChoice: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Which app do you want twice?") {}
            apps
            HStack(spacing: 12) {
                Button("Other app\u{2026}") { state.requestNewClone() }
                    .buttonStyle(PillButtonStyle(kind: .secondary, isCompact: true))
                Text("Or drop an app onto this window")
                    .font(Typeface.body(.small))
                    .foregroundStyle(Palette.faint)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .disabled(state.isProcessing)
    }

    @ViewBuilder
    private var apps: some View {
        if !state.hasSurveyedApps {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Looking for apps on your Mac\u{2026}")
                    .font(Typeface.body())
                    .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 124)
            .accessibilityElement(children: .combine)
        } else if state.supportedApps.isEmpty {
            Text("No supported apps found in Applications. Clonely works with Electron apps such as Claude, Slack and Visual Studio Code.")
                .font(Typeface.body())
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            TileGrid(columns: .adaptive(minimum: 112, maximum: 150), spacing: 8) {
                ForEach(state.supportedApps, id: \.self) { AppTile(app: $0) }
            }
            .padding(.horizontal, -8)
        }
    }

    private var settingsButton: some View {
        Button { state.open(.settings(.general)) } label: {
            Label { Text("Settings") } icon: { ClonelyGlyph(name: .settings, size: 18) }
        }
        .buttonStyle(IconButtonStyle())
        .help("Settings")
        .accessibilityLabel("Settings")
        .padding(12)
    }
}

private struct AppTile: View {
    @EnvironmentObject private var state: MainViewModel
    let app: URL

    private var name: String { app.deletingPathExtension().lastPathComponent }

    var body: some View {
        Button { state.requestNewClone(from: app) } label: {
            VStack(spacing: 8) {
                FileIcon(path: app.path, size: 72)
                Text(name)
                    .font(Typeface.medium(.small))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(TileButtonStyle())
        .help("New clone of \(name)")
        .accessibilityLabel("New clone of \(name)")
    }
}
