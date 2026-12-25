import Foundation

extension GitHubAPI {
    /// Removes every file under the given folders in one commit (the git data API), so a whole project or
    /// chat goes at once. Returns how many files went. Nothing to remove: no commit.
    @discardableResult
    public func deleteFolders(owner: String, repo: String, folders: [String], message: String) async throws -> Int {
        let prefixes = folders.map { $0.hasSuffix("/") ? $0 : $0 + "/" }.filter { $0.count > 1 && !$0.contains("..") }
        guard !prefixes.isEmpty else { return 0 }
        struct Repo: Decodable { var defaultBranch: String }
        struct Ref: Decodable { struct O: Decodable { var sha: String }; var object: O }
        struct Commit: Decodable { struct T: Decodable { var sha: String }; var tree: T }
        struct Tree: Decodable { struct E: Decodable { var path: String; var type: String }; var tree: [E] }
        struct Sha: Decodable { var sha: String }
        let branch = try Self.decode(Repo.self, try await request("GET", "/repos/\(owner)/\(repo)"), "open \(repo)").defaultBranch
        for _ in 0..<3 {
            let head = try Self.decode(Ref.self, try await request("GET", "/repos/\(owner)/\(repo)/git/ref/heads/\(branch)"), "read \(repo)").object.sha
            let treeSha = try Self.decode(Commit.self, try await request("GET", "/repos/\(owner)/\(repo)/git/commits/\(head)"), "read \(repo)").tree.sha
            let all = try Self.decode(Tree.self, try await request("GET", "/repos/\(owner)/\(repo)/git/trees/\(treeSha)?recursive=1"), "read \(repo)").tree
            let gone = all.filter { e in e.type == "blob" && prefixes.contains { e.path.hasPrefix($0) } }.map(\.path)
            guard !gone.isEmpty else { return 0 }
            let entries: [[String: Any]] = gone.map { ["path": $0, "mode": "100644", "type": "blob", "sha": NSNull()] }
            let newTree = try Self.decode(Sha.self, try await request("POST", "/repos/\(owner)/\(repo)/git/trees", body: ["base_tree": treeSha, "tree": entries]), "remove files").sha
            let commit = try Self.decode(Sha.self, try await request("POST", "/repos/\(owner)/\(repo)/git/commits", body: ["message": message, "tree": newTree, "parents": [head]]), "remove files").sha
            let moved = try await request("PATCH", "/repos/\(owner)/\(repo)/git/refs/heads/\(branch)", body: ["sha": commit, "force": false])
            if moved.ok { return gone.count }
            if moved.status != 422 { throw FriendlyError("GitHub couldn't remove the files.", detail: moved.text) }
            // Someone saved in between: start again from the new head.
        }
        throw FriendlyError("Another save got there first and Rocket couldn't remove the files.", action: "Try again")
    }
}

extension GitHubAPI {
    /// Removes one branch. Already gone counts as done.
    public func deleteBranch(owner: String, repo: String, branch: String) async throws {
        let r = try await request("DELETE", "/repos/\(owner)/\(repo)/git/refs/heads/\(Self.encodePath(branch))")
        if r.ok || r.status == 404 || (r.status == 422 && r.text.contains("Reference does not exist")) { return }
        throw FriendlyError("GitHub couldn't remove the app's code.", detail: "HTTP \(r.status): \(Self.githubMessage(r))")
    }

    /// Removes one release file for good. Already gone counts as done.
    public func eraseAsset(owner: String, repo: String, id: Int) async throws {
        let r = try await request("DELETE", "/repos/\(owner)/\(repo)/releases/assets/\(id)")
        guard r.ok || r.status == 404 else { throw FriendlyError("GitHub couldn't remove a Canvas file.", detail: "HTTP \(r.status): \(Self.githubMessage(r))") }
    }

    /// Removes a release, its files and its tag. Already gone counts as done.
    public func eraseRelease(owner: String, repo: String, tag: String) async throws {
        let r = try await request("GET", "/repos/\(owner)/\(repo)/releases/tags/\(tag)")
        if r.status != 404 {
            let release = try Self.decode(GitHubRelease.self, r, "read the database backup")
            let d = try await request("DELETE", "/repos/\(owner)/\(repo)/releases/\(release.id)")
            guard d.ok || d.status == 404 else { throw FriendlyError("GitHub couldn't remove the database backup.", detail: "HTTP \(d.status): \(Self.githubMessage(d))") }
        }
        let t = try await request("DELETE", "/repos/\(owner)/\(repo)/git/refs/tags/\(tag)")
        guard t.ok || t.status == 404 || t.status == 422 else { throw FriendlyError("GitHub couldn't remove the database backup.", detail: "HTTP \(t.status): \(Self.githubMessage(t))") }
    }
}

extension Canvas {
    /// The release files behind this Canvas, older versions included.
    var assetIds: Set<Int> { Set(items.flatMap { [$0.assetRef].compactMap { $0 } + $0.versions }.compactMap { Int($0) }) }
}

/// What the Delete question says, so it matches what really happens to this app.
public enum DeleteWords {
    public static func message(_ p: Project, published: Bool) -> String {
        var s = p.isBranchProject
            ? "This erases the app's code, chats, roadmap and Canvas files from your GitHub and from Rocket's computer. You get 5 seconds to undo. After that, Rocket can't bring it back. Old copies of its chats can stay in your private GitHub storage's history."
            : "Its chats and roadmap are erased from Rocket. You get 5 seconds to undo. The app's own GitHub repository, \(p.repo), is archived and not deleted, so the code is kept."
        if published { s += " Its public web page stays up. To remove the page, cancel and take the app off the web first." }
        return s
    }
}

extension RocketDataRepo {
    @discardableResult
    public func updateChats(_ slug: String, _ message: String, _ change: (inout ChatsFile) -> Void) async throws -> ChatsFile {
        try await api.update(ChatsFile.self, owner: owner, repo: Self.name, path: "projects/\(slug)/chats.json", message: message, initial: ChatsFile(), change: change)
    }

    /// deleted.json: projects and chats that are gone. Written first, so nothing can bring them back:
    /// the phone's reads and the build computer's saves both leave these out.
    public func deleted() async throws -> DeletedFile {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: DeletedFile.path) else { return DeletedFile() }
        return (try? JSONCoding.decoder.decode(DeletedFile.self, from: f.content)) ?? DeletedFile()
    }

    public func markDeleted(projects: [String] = [], chats: [String] = []) async throws {
        _ = try await api.update(DeletedFile.self, owner: owner, repo: Self.name, path: DeletedFile.path, message: "rocket: deleted",
                                 initial: DeletedFile()) { f in
            f.projects = Array(Set(f.projects + projects)).sorted()
            f.chats = Array(Set(f.chats + chats)).sorted()
        }
    }

    /// A project's data really goes: its code (the project/<slug> branch), its Canvas files, its database
    /// backup, its folder, every chat's messages, and its line in the index.
    /// The folder goes after the branch and files: it's the list of what to remove, so a delete that stops
    /// halfway can run again and finish. Every step is safe to repeat.
    /// A project with its own repository keeps it: only what's in rocket-data goes.
    @discardableResult
    public func removeProject(_ slug: String, chatIds: [String]) async throws -> ProjectsIndex {
        guard Slug.isSafe(slug) else { throw FriendlyError("Rocket couldn't delete this project: its name isn't one Rocket makes.", detail: slug) }
        let folder = "projects/\(slug)"
        let chats = try await stored(ChatsFile.self, "\(folder)/chats.json")?.chats.map(\.id) ?? []
        let milestones = try await stored(Roadmap.self, "\(folder)/roadmap.json")?.milestones ?? []
        var ids = Set(chatIds + chats + milestones.compactMap(\.threadId) + [slug])
        // The build computer names a milestone's chat m-<start of the milestone's id>-…; one the roadmap lost track of goes too.
        let marks = milestones.map { "m-\($0.id.prefix(8))-" }.filter { $0.count == 11 }
        if !marks.isEmpty {
            let threads: [GitHubEntry] = try await api.listDirectory(owner: owner, repo: Self.name, path: "threads")
            ids.formUnion(threads.map(\.name).filter { n in marks.contains { n.hasPrefix($0) } })
        }
        try await markDeleted(projects: [slug], chats: Array(ids))

        let files = try await stored(Canvas.self, "\(folder)/canvas.json")?.assetIds ?? []
        if !files.isEmpty {
            // An app brought back from a ZIP can share Canvas files with the one it came from: those stay.
            var shared = Set<Int>()
            for other in try await projects().projects where other.slug != slug {
                shared.formUnion(try await stored(Canvas.self, "projects/\(other.slug)/canvas.json")?.assetIds ?? [])
            }
            for id in files.subtracting(shared).sorted() { try await api.eraseAsset(owner: owner, repo: Self.name, id: id) }
        }
        if let app = try await stored(AppDataConfig.self, "\(folder)/supabase.json")?.appId, !app.isEmpty {
            try await api.eraseRelease(owner: owner, repo: Self.name, tag: LiveBackup.tag(appId: app))
        }
        try await removeProjectBranch(slug)
        try await api.deleteFolders(owner: owner, repo: Self.name, folders: [folder] + ids.sorted().map { "threads/\($0)" },
                                    message: "rocket: delete project \(slug)")
        return try await updateProjects("rocket: delete \(slug)") { idx in idx.projects.removeAll { $0.slug == slug } }
    }

    /// The project's code: its own branch of rocket-data, never any other branch.
    public func removeProjectBranch(_ slug: String) async throws {
        guard Slug.isSafe(slug) else { return }
        try await api.deleteBranch(owner: owner, repo: Self.name, branch: "project/\(slug)")
    }

    /// Apps deleted before Delete also erased the code: their branch is still in rocket-data.
    /// Only ones the owner deleted (deleted.json), never an app that's merely missing from the list.
    public func leftovers() async throws -> [Leftover] {
        struct Ref: Decodable { var ref: String }
        let gone = Set(try await deleted().projects)
        guard !gone.isEmpty else { return [] }
        let prefix = "refs/heads/project/"
        var found = Set<Leftover>()
        for page in 1...20 {
            let r = try await api.request("GET", "/repos/\(owner)/\(Self.name)/git/matching-refs/heads/project?per_page=100&page=\(page)")
            let refs = try GitHubAPI.decode([Ref].self, r, "list your old apps")
            found.formUnion(refs.compactMap { $0.ref.hasPrefix(prefix) ? String($0.ref.dropFirst(prefix.count)) : nil }
                .filter { gone.contains($0) && Slug.isSafe($0) }.map { Leftover(slug: $0) })
            if refs.count < 100 { break }
        }
        return found.sorted { $0.slug < $1.slug }
    }

    /// Finishes an old delete. Checks again that the owner deleted this app before anything goes.
    public func eraseLeftover(_ slug: String) async throws {
        guard try await deleted().projects.contains(slug) else { throw FriendlyError("This app isn't deleted, so Rocket left it alone.", action: "OK") }
        try await removeProject(slug, chatIds: [])
    }

    /// A file as it is stored, deleted chats included; nil when it isn't there or can't be read.
    private func stored<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T? {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: path) else { return nil }
        return try? JSONCoding.decoder.decode(T.self, from: f.content)
    }

    /// One chat goes, whole: its messages, its line in the project's chat list, and a tombstone in
    /// deleted.json so nothing (a stale save, a relaunch, the build computer) brings it back.
    /// The first chat (id == slug) is deleted the same way as any other chat.
    public func removeChat(_ slug: String, id: String) async throws {
        try await markDeleted(chats: [id])
        try await api.deleteFolders(owner: owner, repo: Self.name, folders: ["threads/\(id)"], message: "rocket: delete chat \(id)")
        try await updateChats(slug, "rocket: delete chat \(id)") { $0.chats.removeAll { $0.id == id } }
    }
}

/// An app that was deleted while its code stayed behind.
public struct Leftover: Equatable, Hashable, Identifiable, Sendable {
    public var slug: String
    public var id: String { slug }
    public init(slug: String) { self.slug = slug }
    /// "what-model-are" -> "What Model Are" (the name it had is gone with its line in the list).
    public var name: String { slug.split(separator: "-").map { String($0.prefix(1).uppercased() + $0.dropFirst()) }.joined(separator: " ") }
}

/// Projects and chats that were deleted (rocket-data/deleted.json).
public struct DeletedFile: Codable, Equatable, Sendable {
    public static let path = "deleted.json"
    public var projects: [String] = []
    public var chats: [String] = []
    public init(projects: [String] = [], chats: [String] = []) { self.projects = projects; self.chats = chats }
}

/// Deletes waiting for their Undo window, kept on the phone so a delete still happens if Rocket is
/// closed or killed before the 5 seconds are up (it runs on the next launch).
public struct PendingDelete: Codable, Equatable, Identifiable, Sendable {
    public var id: String { kind + ":" + slug + ":" + (chatId ?? "") }
    public var kind: String          // "project", "chat", or "computer" (gone from GitHub, still on Rocket's computer)
    public var slug: String
    public var chatId: String?
    public var chatIds: [String]
    public var repo: String
    public var branchProject: Bool
    public var name: String
    public var due: Date
    public init(kind: String, slug: String, chatId: String? = nil, chatIds: [String] = [], repo: String = "", branchProject: Bool = false, name: String, due: Date) {
        self.kind = kind; self.slug = slug; self.chatId = chatId; self.chatIds = chatIds; self.repo = repo
        self.branchProject = branchProject; self.name = name; self.due = due
    }
}

public enum PendingDeletes {
    public static let key = "pendingDeletes"
    public static let computer = "computer"
    /// What's left once a project is gone from GitHub: the copy on Rocket's computer.
    public static func computerCopy(of p: PendingDelete) -> PendingDelete {
        PendingDelete(kind: computer, slug: p.slug, chatIds: p.chatIds, name: p.name, due: p.due)
    }
    public static func load(_ d: UserDefaults = .standard) -> [PendingDelete] {
        d.data(forKey: key).flatMap { try? JSONCoding.decoder.decode([PendingDelete].self, from: $0) } ?? []
    }
    public static func save(_ list: [PendingDelete], _ d: UserDefaults = .standard) {
        d.set(try? JSONCoding.encoder.encode(list), forKey: key)
    }
    /// What the screen hides right away: pending projects and chats.
    public static func hiddenProjects(_ list: [PendingDelete]) -> Set<String> { Set(list.filter { $0.kind == "project" }.map(\.slug)) }
    public static func hiddenChats(_ list: [PendingDelete]) -> Set<String> { Set(list.compactMap(\.chatId)) }

    /// Runs every delete whose Undo window is over (all of them when `all`); returns the ones still waiting or failed, plus the errors.
    public static func run(_ list: [PendingDelete], repo: RocketDataRepo, now: Date = Date(), all: Bool = false) async -> (left: [PendingDelete], errors: [(PendingDelete, Error)]) {
        var left: [PendingDelete] = [], errors: [(PendingDelete, Error)] = []
        for p in list {
            // Rocket's computer is cleared by the app, not through GitHub.
            guard p.kind != computer else { left.append(p); continue }
            guard all || p.due <= now else { left.append(p); continue }
            do {
                if p.kind == "project" { _ = try await repo.removeProject(p.slug, chatIds: p.chatIds) }
                else if let c = p.chatId { try await repo.removeChat(p.slug, id: c) }
            } catch { left.append(p); errors.append((p, error)) }
        }
        return (left, errors)
    }
}
