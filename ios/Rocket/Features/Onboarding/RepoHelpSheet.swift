import SwiftUI
import RocketCore

struct RepoHelpItem: Identifiable {
    let error: GitHubAPI.RepoCreationError
    var id: String { error.name + "\(error.status)" }
}

/// GitHub wouldn't create a repo. Shows GitHub's own words, the one-time fix, and a do-it-yourself fallback.
struct RepoHelpSheet: View {
    let error: GitHubAPI.RepoCreationError
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                            .font(.system(size: 28)).foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("GitHub said no").font(.title2.bold())
                            Text("HTTP \(error.status): \(error.githubMessage)")
                                .font(.footnote.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }

                    StepCard(number: 1, title: "Let Rocket see \(error.name)",
                             text: "On GitHub, open Installed GitHub Apps, tap Configure next to Rocket, make sure \(error.name) is ticked under “Only select repositories”, and tap Save. If GitHub shows “Review request”, accept it too.")
                    Button { openURL(URL(string: "https://github.com/settings/installations")!) } label: {
                        Label("Open Installed GitHub Apps", systemImage: "arrow.up.right.square")
                    }.buttonStyle(SecondaryButtonStyle())

                    Button {
                        dismiss()
                        Task { await model.retryAfterRepoHelp() }
                    } label: { Label("Try again", systemImage: "arrow.clockwise") }
                        .buttonStyle(AccentButtonStyle())
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Can't create \(error.name)")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

struct StepCard: View {
    var number: Int
    var title: String
    var text: String
    @Environment(Appearance.self) private var appearance

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.bold()).foregroundStyle(appearance.onAccent)
                .frame(width: 28, height: 28)
                .background(appearance.accentGradient, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
