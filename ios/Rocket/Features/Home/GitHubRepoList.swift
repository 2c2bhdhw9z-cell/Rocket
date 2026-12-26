import SwiftUI
import RocketCore

/// The GitHub side of "Bring in a project": your repos (private ones included), with search.
struct GitHubRepoPicker: View {
    @Binding var url: String
    @Binding var name: String
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var pasting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if pasting {
                RKSection {
                    TextField("github.com/you/repo", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Name (optional)", text: $name)
                }
                Button("Choose from my repos") { pasting = false; url = "" }.buttonStyle(TextButtonStyle())
            } else {
                RKSearch(prompt: "Search my repos", text: $query)
                content
                Button("Paste a link instead") { pasting = true; url = "" }.buttonStyle(TextButtonStyle())
            }
        }
        .task { if model.githubRepos == nil { await model.loadGitHubRepos() } }
    }

    private var shown: [GitHubRepo] {
        let all = model.githubRepos ?? []
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.name.lowercased().contains(q) || ($0.description ?? "").lowercased().contains(q) }
    }

    @ViewBuilder private var content: some View {
        if model.githubReposLoading && model.githubRepos == nil {
            ProgressView().frame(maxWidth: .infinity, minHeight: 140)
        } else if let problem = model.githubReposProblem, model.githubRepos == nil {
            VStack(spacing: 14) {
                Text(problem).tkFont(16).foregroundStyle(Color.soft).multilineTextAlignment(.center)
                if model.signInEnded || model.token == nil {
                    Button("Sign in again") { model.signInAgain() }.buttonStyle(CompactCapsuleStyle())
                } else {
                    Button("Try again") { Task { await model.loadGitHubRepos() } }.buttonStyle(CompactCapsuleStyle())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 140)
        } else if shown.isEmpty {
            Text(query.isEmpty ? "No repos on this GitHub account yet." : "No repos match “\(query)”.")
                .tkFont(16).foregroundStyle(Color.soft).frame(maxWidth: .infinity, minHeight: 120)
        } else {
            RKGroup {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { RKDivider() }
                    let picked = url == r.htmlUrl
                    Button {
                        url = r.htmlUrl
                        name = Naming.fromFile(r.name)
                    } label: {
                        RKRow(icon: r.private ? "lock" : "globe", title: r.name, subtitle: about(r), accessory: picked ? .check : .plain)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(r.private ? "Private" : "Public")
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
        }
    }

    private func about(_ r: GitHubRepo) -> String {
        [r.description.flatMap { $0.isEmpty ? nil : $0 }, (r.pushedAt ?? r.updatedAt).map { "Changed \(shortAgo($0))" }].compactMap { $0 }.joined(separator: "\n")
    }
}
