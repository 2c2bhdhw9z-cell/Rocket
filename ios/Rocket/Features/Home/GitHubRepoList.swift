import SwiftUI
import RocketCore

/// The GitHub tab of "Bring in a project": the signed-in account's repos (private included), with search.
struct GitHubRepoPicker: View {
    @Binding var url: String
    @Binding var name: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var pasting = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(alignment: .leading, spacing: 12) {
            if pasting {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name (optional)", text: $name)
                        .tkFont(16).padding(.horizontal, 16).frame(minHeight: 54)
                    Rectangle().fill(t.hairline).frame(height: 1).padding(.leading, 16)
                    TextField("github.com/you/repo", text: $url)
                        .tkFont(16).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(.horizontal, 16).frame(minHeight: 54)
                }
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
                Button("Choose from my repos") { pasting = false; url = "" }
                    .tkFont(14, weight: .medium).foregroundStyle(appearance.accentText)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(t.secondary)
                    TextField("Search my repos", text: $query)
                        .tkFont(16).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                .padding(.horizontal, 14).frame(height: 44)
                .background(Capsule().fill(t.text.opacity(0.07)))

                content(t)

                Button("Paste a link instead") { pasting = true; url = "" }
                    .tkFont(14, weight: .medium).foregroundStyle(appearance.accentText)
                    .frame(maxWidth: .infinity)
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

    @ViewBuilder private func content(_ t: TK) -> some View {
        if model.githubReposLoading && model.githubRepos == nil {
            HStack(spacing: 10) { ProgressView(); Text("Loading your repos…").tkFont(15).foregroundStyle(t.secondary) }
                .frame(maxWidth: .infinity, minHeight: 120)
        } else if let problem = model.githubReposProblem, model.githubRepos == nil {
            VStack(spacing: 12) {
                Text(problem).tkFont(15).foregroundStyle(t.secondary).multilineTextAlignment(.center)
                HStack(spacing: 20) {
                    Button("Try again") { Task { await model.loadGitHubRepos() } }
                    if problem.localizedCaseInsensitiveContains("sign-in") {
                        Button("Sign in") { model.signOut() }
                    }
                }
                .tkFont(15, weight: .semibold).foregroundStyle(appearance.accentText)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else if shown.isEmpty {
            Text(query.isEmpty ? "No repos on this GitHub account yet." : "No repos match “\(query)”.")
                .tkFont(15).foregroundStyle(t.secondary).frame(maxWidth: .infinity, minHeight: 100)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                    let picked = url == r.htmlUrl
                    Button {
                        url = r.htmlUrl
                        name = r.name.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(r.name).tkFont(16, weight: .semibold).foregroundStyle(t.text).lineLimit(1)
                                    Text(r.private ? "Private" : "Public").tkFont(11, weight: .medium).foregroundStyle(t.secondary)
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .overlay(Capsule().strokeBorder(t.text.opacity(0.18)))
                                }
                                if let d = r.description, !d.isEmpty {
                                    Text(d).tkFont(14).foregroundStyle(t.secondary).lineLimit(2)
                                }
                                if let at = r.pushedAt ?? r.updatedAt {
                                    Text("Updated \(shortAgo(at))").tkFont(12).foregroundStyle(t.tertiary)
                                }
                            }
                            Spacer(minLength: 4)
                            if picked {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(t.dark ? Color.black : Color.white)
                                    .frame(width: 22, height: 22).background(Circle().fill(t.text))
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                    if i < shown.count - 1 { Rectangle().fill(t.hairline).frame(height: 0.5).padding(.leading, 16) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
        }
    }
}
