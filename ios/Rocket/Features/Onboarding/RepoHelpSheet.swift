import SwiftUI
import RocketCore

struct RepoHelpItem: Identifiable {
    let error: GitHubAPI.RepoCreationError
    var id: String { error.name + "\(error.status)" }
}

/// GitHub wouldn't create a place for an app. Says the one-time fix, with GitHub's own words underneath.
struct RepoHelpSheet: View {
    let error: GitHubAPI.RepoCreationError
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        RKForm {
            Text("GitHub said no to \(error.name). Rocket needs to be let in once.").tkFont(17).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            NumberedSteps(steps: [
                "Open GitHub with the button below and tap Configure next to Rocket.",
                "Make sure \(error.name) is ticked under “Only select repositories”, then tap Save. If it says “Review request”, accept it too.",
                "Come back here and tap Try again.",
            ])
            .card()
            Button("Open GitHub") { openURL(URL(string: "https://github.com/settings/installations")!) }.buttonStyle(SecondaryButtonStyle())
            Button("Try again") {
                dismiss()
                Task { await model.retryAfterRepoHelp() }
            }
            .buttonStyle(AccentButtonStyle())
            RKFootnote("GitHub's answer: \(error.githubMessage) (\(error.status))").textSelection(.enabled)
        }
        .pageHeader("Let Rocket in")
        .tkSheet()
        .fitSheet()
    }
}
