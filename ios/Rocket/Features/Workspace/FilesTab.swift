import SwiftUI
import RocketCore

/// The project's files, read straight from GitHub (folders first). Tap a file to read it.
struct FilesTab: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var path: [String] = []
    @State private var entries: [RepoEntry] = []
    @State private var loading = false
    @State private var problem: String?
    @State private var open: OpenFile?

    struct OpenFile: Identifiable { var id: String { path }; var path: String; var text: String; var sha: String? = nil; var editable: Bool = true }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch").foregroundStyle(appearance.accentColor)
                    Text(project.branch ?? "main").tkFont(14, weight: .semibold).lineLimit(1)
                }
                .padding(.horizontal, 14).frame(minHeight: 36)
                .glassEffect(.regular, in: Capsule())
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        crumb(project.name, depth: 0)
                        ForEach(Array(path.enumerated()), id: \.offset) { i, p in
                            Image(systemName: "chevron.right").tkFont(10, weight: .bold).foregroundStyle(t.tertiary)
                            crumb(p, depth: i + 1)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                VStack(spacing: 0) {
                    if loading && entries.isEmpty {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    } else if let problem {
                        Text(problem).tkFont(14).foregroundStyle(t.secondary).padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if entries.isEmpty {
                        Text("No files yet. Ask for a change in Chat and Rocket writes them here.")
                            .tkFont(14).foregroundStyle(t.secondary).padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { Rectangle().fill(t.hairline).frame(height: 1).padding(.leading, 54) }
                        Button { tap(e) } label: { row(e, t) }.buttonStyle(.plain)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(t.hairline))
            }
            .padding(16)
        }
        .refreshable { await load() }
        .task(id: path) { await load() }
        .task {
            if model.demo, LaunchOptions.screen == "workspace-file-edit" {
                open = OpenFile(path: "src/App.tsx", text: DemoData.fileText("src/App.tsx"), sha: "demo", editable: true)
            }
        }
        .sheet(item: $open) { f in FileViewer(file: f, project: project) }
    }

    private func crumb(_ title: String, depth: Int) -> some View {
        Button { path = Array(path.prefix(depth)) } label: {
            Text(title).tkFont(13, weight: depth == path.count ? .semibold : .regular)
                .foregroundStyle(depth == path.count ? Color.primary : Color.secondary)
                .frame(minHeight: 32)
        }
        .buttonStyle(.plain)
    }

    private func row(_ e: RepoEntry, _ t: TK) -> some View {
        HStack(spacing: 14) {
            Image(systemName: e.isFolder ? "folder.fill" : icon(e.name))
                .tkFont(17)
                .foregroundStyle(e.isFolder ? appearance.accentColor : t.secondary)
                .frame(width: 24)
            Text(e.name).tkFont(16).foregroundStyle(t.text).lineLimit(1)
            Spacer()
            if let s = e.size, !e.isFolder { Text(size(s)).tkFont(12).foregroundStyle(t.tertiary) }
            if e.isFolder { Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary) }
        }
        .padding(.horizontal, 16).frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private func icon(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "webp", "svg": return "photo"
        case "md", "txt": return "doc.text"
        case "json", "yml", "yaml", "toml": return "curlybraces"
        default: return "chevron.left.forwardslash.chevron.right"
        }
    }

    private func size(_ b: Int) -> String { b < 1024 ? "\(b) B" : String(format: "%.1f KB", Double(b) / 1024) }

    private func tap(_ e: RepoEntry) {
        if e.isFolder { path.append(e.name); return }
        Task {
            if model.demo { open = OpenFile(path: e.path, text: DemoData.fileText(e.path), sha: "demo"); return }
            guard let api = model.api, let owner = model.storageOwner else { return }
            do {
                let f = try await api.getFile(owner: owner, repo: project.repo, path: e.path, ref: project.branch)
                if let f, let text = String(data: f.content, encoding: .utf8) {
                    open = OpenFile(path: e.path, text: text, sha: f.sha, editable: true)
                } else {
                    open = OpenFile(path: e.path, text: "This file isn't text, so it can't be edited here.", editable: false)
                }
            } catch { problem = (error as? FriendlyError)?.message ?? "Couldn't open that file. Pull to try again." }
        }
    }

    private func load() async {
        problem = nil
        let dir = path.joined(separator: "/")
        if model.demo { entries = DemoData.files(dir); return }
        guard let api = model.api, let owner = model.storageOwner else { problem = "Sign in to GitHub to see files."; return }
        loading = true
        defer { loading = false }
        do { entries = try await api.listDirectory(owner: owner, repo: project.repo, path: dir, ref: project.branch) }
        catch { problem = (error as? FriendlyError)?.message ?? "Couldn't list the files. Pull to try again." }
    }
}

struct FileViewer: View {
    let file: FilesTab.OpenFile
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var text: String
    @State private var saving = false
    @State private var problem: String?
    @State private var saved = false
    @FocusState private var focused: Bool

    init(file: FilesTab.OpenFile, project: Project) {
        self.file = file
        self.project = project
        _text = State(initialValue: file.text)
    }

    private var dirty: Bool { text != file.text }

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text((file.path as NSString).lastPathComponent).tkFont(17, weight: .semibold).lineLimit(1)
                    if dirty { Text("Unsaved").tkFont(12).foregroundStyle(.orange) }
                    else if saved { Text("Saved as a checkpoint").tkFont(12).foregroundStyle(.secondary) }
                }
                Spacer()
                if file.editable {
                    if saving { ProgressView().controlSize(.small) }
                    else {
                        Button("Save") { Task { await save() } }
                            .tkFont(15, weight: .semibold)
                            .foregroundStyle(appearance.accentText)
                            .disabled(!dirty)
                    }
                }
                GlassCircle(systemName: "xmark", label: "Close") { dismiss() }
            }
            .padding(16)
            if let problem { Text(problem).tkFont(13).foregroundStyle(.orange).padding(.horizontal, 16).padding(.bottom, 8) }
            if file.editable {
                TextEditor(text: $text)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(t.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .padding(.horizontal, 8)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    Text(file.text).tkFont(13, design: .monospaced).foregroundStyle(t.text)
                        .textSelection(.enabled).padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .presentationCornerRadius(40)
        .presentationBackground(t.sheet)
        .onAppear { if file.editable { focused = true } }
    }

    private func save() async {
        saving = true
        problem = nil
        defer { saving = false }
        do {
            try await model.saveFile(project, path: file.path, text: text, sha: file.sha)
            saved = true
        } catch let e as FriendlyError { problem = e.message }
        catch { problem = "Rocket couldn't save that file. Try again." }
    }
}
