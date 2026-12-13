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

    /// A project's data really goes: its folder, every chat's messages, and its line in the index.
    public func removeProject(_ slug: String, chatIds: [String]) async throws -> ProjectsIndex {
        let ids = Set(chatIds + [slug])
        try await markDeleted(projects: [slug], chats: Array(ids))
        try await api.deleteFolders(owner: owner, repo: Self.name, folders: ["projects/\(slug)"] + ids.sorted().map { "threads/\($0)" },
                                    message: "rocket: delete project \(slug)")
        return try await updateProjects("rocket: delete \(slug)") { idx in idx.projects.removeAll { $0.slug == slug } }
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
    public var kind: String          // "project" or "chat"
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
            guard all || p.due <= now else { left.append(p); continue }
            do {
                if p.kind == "project" { _ = try await repo.removeProject(p.slug, chatIds: p.chatIds) }
                else if let c = p.chatId { try await repo.removeChat(p.slug, id: c) }
            } catch { left.append(p); errors.append((p, error)) }
        }
        return (left, errors)
    }
}
