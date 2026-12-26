import SwiftUI
import RocketCore

/// Bring in a project: from a ZIP file or one of your GitHub repos.
struct ImportSheet: View {
    var done: (Project) -> Void
    @Environment(AppModel.self) private var model
    enum Source: Hashable { case zip, github }
    @State private var source: Source = LaunchOptions.screen == "home-import-github" ? .github : .zip
    @State private var name = ""
    @State private var url = ""
    @State private var zip: (name: String, data: Data)?
    @State private var picking = false
    @State private var working = false

    var body: some View {
        RKForm {
            RKSegments(options: [(.zip, "ZIP file"), (.github, "GitHub")], selection: $source)
            if source == .github {
                GitHubRepoPicker(url: $url, name: $name)
            } else {
                RKSection {
                    Button { picking = true } label: {
                        HStack(spacing: 14) {
                            Image(ic: zip == nil ? "folder" : "zip").icon(24).foregroundStyle(Color.soft)
                            Text(zip?.name ?? "Choose a ZIP").lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Image(ic: zip == nil ? "go" : "check").icon(16).foregroundStyle(zip == nil ? Color.faint : Color.ink)
                        }
                    }
                    TextField("Name (optional)", text: $name)
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            Button {
                working = true
                Task {
                    let p = await model.importProject(name: finalName, zip: source == .zip ? zip?.data : nil,
                                                      githubURL: source == .github ? githubURL : nil)
                    working = false
                    if let p { done(p) }
                }
            } label: { if working { ProgressView() } else { Text("Bring it in") } }
            .buttonStyle(AccentButtonStyle())
            .disabled(!ready || working)
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .pageHeader("Bring in a project")
        .tkSheet()
        // Every file shows; anything that isn't a ZIP is explained.
        .filePicker(isPresented: $picking, multiple: false) { picked in
            guard let f = picked.first else { return }
            guard (f.name as NSString).pathExtension.lowercased() == "zip" else {
                model.problem = FriendlyError("Pick a ZIP of the app. To bring in a folder, zip it in Files first (hold it, then Compress).", action: "OK"); return
            }
            if f.data.count > 100 * 1024 * 1024 { model.problem = FriendlyError("That ZIP is over 100 MB.", action: "OK"); return }
            zip = (f.name, f.data)
            if name.isEmpty { name = Naming.fromFile((f.name as NSString).deletingPathExtension) }
        }
    }

    /// Accepts "owner/repo", "github.com/owner/repo" or a full https address.
    private var githubURL: String {
        var u = url.trimmingCharacters(in: .whitespaces)
        if u.hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
        if !u.hasPrefix("https://") { u = u.hasPrefix("github.com/") ? "https://" + u : "https://github.com/" + u }
        return u
    }

    private var finalName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { return n }
        return Naming.fromFile(url.split(separator: "/").last.map(String.init) ?? "")
    }

    private var ready: Bool {
        switch source {
        case .zip: return zip != nil
        case .github:
            let u = githubURL.lowercased()
            return u.hasPrefix("https://github.com/") && u.split(separator: "/").count >= 4
        }
    }
}
