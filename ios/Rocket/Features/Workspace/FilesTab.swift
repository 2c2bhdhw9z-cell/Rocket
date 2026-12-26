import SwiftUI
import RocketCore

/// Files: the code, read straight from GitHub (folders first), and the things pinned for this app.
struct FilesTab: View {
    let project: Project
    @Binding var tab: WorkspaceTab
    /// Something was sent to the chat (Ask about this, Tidy up).
    var asked: () -> Void
    @Environment(AppModel.self) private var model
    @State private var path: [String] = []
    @State private var entries: [RepoEntry] = []
    @State private var loading = false
    @State private var problem: String?
    @State private var open: OpenFile?

    struct OpenFile: Identifiable { var id: String { path }; var path: String; var text: String; var sha: String? = nil; var editable: Bool = true }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BigTitle("Files")
                RKSegments(options: [(WorkspaceTab.files, "Code"), (.canvas, "Pinned")], selection: $tab)
                if tab == .canvas { PinnedBoard(project: project, asked: asked) } else { code }
            }
            .frame(maxWidth: 700).frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { if tab == .canvas { await model.loadCanvas(project.slug) } else { await load() } }
        .task(id: path) { await load() }
        .task {
            if model.demo, LaunchOptions.screen == "workspace-file-edit" {
                open = OpenFile(path: "src/App.tsx", text: DemoData.fileText("src/App.tsx"), sha: "demo", editable: true)
            }
        }
        .sheet(item: $open) { f in FileViewer(file: f, project: project) }
    }

    @ViewBuilder private var code: some View {
        if let folder = path.last {
            Button { withAnimation(.smooth(duration: 0.25)) { _ = path.removeLast() } } label: {
                HStack(spacing: 6) { Image(ic: "back").icon(20); Text(folder).tkFont(17, weight: .semibold) }
                    .foregroundStyle(Color.ink).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back from \(folder)")
        }
        if let problem { QuietNote(text: problem).padding(.horizontal, 8) }
        if entries.isEmpty {
            if loading { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
            else if problem == nil { RKFootnote("No files yet. Ask for something in the chat and Rocket writes them here.") }
        } else {
            RKGroup {
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                    if i > 0 { RKDivider() }
                    Button { tap(e) } label: {
                        RKRow(icon: e.isFolder ? "folder" : icon(e.name), title: e.name, value: e.isFolder ? nil : e.size.map(size), accessory: e.isFolder ? .chevron : .plain)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if let b = project.branch, b != "main" { RKFootnote("These are on the branch \(b).") }
    }

    private func icon(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "gif", "webp", "svg": return "photo"
        case "md", "txt": return "note"
        case "ts", "tsx", "js", "jsx", "css", "html", "swift", "py", "kt", "rs", "go": return "code"
        default: return "page"
        }
    }

    private func size(_ b: Int) -> String { b < 1024 ? "\(b) B" : String(format: "%.1f KB", Double(b) / 1024) }

    private func tap(_ e: RepoEntry) {
        if e.isFolder { path.append(e.name); return }
        Task {
            if model.demo { open = OpenFile(path: e.path, text: DemoData.fileText(e.path), sha: "demo"); return }
            guard let api = model.api, let owner = model.repoOwner(project) else { return }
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
        guard let api = model.api, let owner = model.repoOwner(project) else { problem = "Sign in to GitHub to see files."; return }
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
        VStack(spacing: 0) {
            if let problem { QuietNote(text: problem).padding(.horizontal, 20).padding(.bottom, 8) }
            else if saved, !dirty { QuietNote(text: "Saved. You can go back to how it was in History.", ic: "check", color: .good).padding(.horizontal, 20).padding(.bottom, 8) }
            if file.editable {
                TextEditor(text: $text)
                    .font(.system(size: 14, design: .monospaced)).foregroundStyle(Color.ink)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .focused($focused)
                    .padding(.horizontal, 12)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    Text(file.text).font(.system(size: 14, design: .monospaced)).foregroundStyle(Color.ink)
                        .textSelection(.enabled).padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            PageHeader(title: (file.path as NSString).lastPathComponent,
                       action: file.editable ? .init(title: "Save", enabled: dirty, busy: saving) { Task { await save() } } : nil)
        }
        .tkSheet()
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
