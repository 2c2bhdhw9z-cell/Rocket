import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct GitHubUser: Codable, Equatable, Sendable {
    public var login: String
    public var id: Int
    public var name: String?
    public var avatarUrl: String?

    public init(login: String, id: Int, name: String? = nil, avatarUrl: String? = nil) {
        self.login = login; self.id = id; self.name = name; self.avatarUrl = avatarUrl
    }
}

public struct GitHubRepo: Codable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var fullName: String
    public var `private`: Bool
    public var archived: Bool?
    public var htmlUrl: String
    public var defaultBranch: String?
    public var description: String?
    public var pushedAt: Date?
    public var updatedAt: Date?

    public init(id: Int, name: String, fullName: String, private isPrivate: Bool, htmlUrl: String) {
        self.id = id; self.name = name; self.fullName = fullName; self.private = isPrivate; self.htmlUrl = htmlUrl
    }
}

/// One item in a repo folder, from the Contents API.
public struct RepoEntry: Codable, Equatable, Sendable, Identifiable {
    public var name: String
    public var path: String
    public var type: String
    public var size: Int?
    public var id: String { path }
    public var isFolder: Bool { type == "dir" }
    public init(name: String, path: String, type: String, size: Int? = nil) {
        self.name = name; self.path = path; self.type = type; self.size = size
    }
    public static func sorted(_ e: [RepoEntry]) -> [RepoEntry] {
        e.sorted { a, b in
            a.isFolder != b.isFolder ? a.isFolder : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }
}

public struct GitHubFile: Equatable, Sendable {
    public var path: String
    public var sha: String
    public var content: Data
}

public struct TokenPermissions: Equatable, Sendable {
    public var kind: String
    public var canAdministerRepos: Bool
    public var summary: [String]
}

/// A small REST client for the GitHub endpoints Rocket uses (rule 2: fixed endpoints only).
public struct GitHubAPI: Sendable {
    public var token: String
    public var transport: HTTPTransport
    public var base = URL(string: "https://api.github.com")!
    /// The sign-in that renews itself (the app's); without it `token` is sent as it is.
    public var session: GitHubSession?

    public init(token: String, transport: HTTPTransport = URLSessionTransport(), session: GitHubSession? = nil) {
        self.token = token; self.transport = transport; self.session = session
    }

    /// Sends a request with the sign-in on it. When GitHub refuses the sign-in, it's renewed and the request goes
    /// once more; only when that can't help is it over.
    func signed(_ request: URLRequest) async throws -> HTTPResponse {
        var req = request
        let sent = try await session?.current() ?? token
        req.setValue("Bearer \(sent)", forHTTPHeaderField: "Authorization")
        var r = try await transport.send(req)
        if r.status == 401, let fresh = try await session?.replacement(for: sent) {
            req.setValue("Bearer \(fresh)", forHTTPHeaderField: "Authorization")
            r = try await transport.send(req)
        }
        if r.status == 401 {
            await session?.markEnded()
            throw FriendlyError.signInEnded(detail: r.text)
        }
        await session?.markWorking()
        return r
    }

    /// A file's raw bytes (works past the 1 MB limit of the JSON contents API), nil when it isn't there.
    public func getRaw(owner: String, repo: String, path: String, ref: String? = nil) async throws -> Data? {
        var p = "/repos/\(owner)/\(repo)/contents/\(Self.encodePath(path))"
        if let ref, !ref.isEmpty { p += "?ref=\(ref.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ref)" }
        let r = try await request("GET", p, accept: "application/vnd.github.raw")
        guard r.status == 200 else { return nil }
        return r.body
    }

    func request(_ method: String, _ path: String, body: Any? = nil, accept: String = "application/vnd.github+json") async throws -> HTTPResponse {
        var req = URLRequest(url: URL(string: base.absoluteString + path)!)
        req.httpMethod = method
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.setValue("rocket-ios", forHTTPHeaderField: "User-Agent")
        // After writes, skip GitHub's 60 s cache (rule 41).
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let r = try await signed(req)
        if r.status == 403 || r.status == 429, r.header("retry-after") != nil || r.header("x-ratelimit-remaining") == "0" {
            throw FriendlyError("GitHub asked Rocket to slow down for a moment.", action: "Try again in a minute", detail: r.text)
        }
        return r
    }

    /// GitHub's own words, e.g. "Resource not accessible by integration".
    public static func githubMessage(_ r: HTTPResponse) -> String {
        struct E: Decodable { var message: String?; var errors: [D]?; struct D: Decodable { var message: String?; var code: String? } }
        guard let e = try? JSONDecoder().decode(E.self, from: r.body) else { return String(r.text.prefix(200)) }
        let extra = (e.errors ?? []).compactMap { $0.message ?? $0.code }.joined(separator: "; ")
        return [e.message, extra.isEmpty ? nil : extra].compactMap { $0 }.joined(separator: ": ")
    }

    static func decode<T: Decodable>(_ t: T.Type, _ r: HTTPResponse, _ what: String) throws -> T {
        guard r.ok, let v = try? JSONCoding.decoder.decode(T.self, from: r.body) else {
            throw FriendlyError("GitHub couldn't \(what) (HTTP \(r.status): \(githubMessage(r))).", detail: "HTTP \(r.status): \(r.text.prefix(300))")
        }
        return v
    }

    public func user() async throws -> GitHubUser {
        try Self.decode(GitHubUser.self, try await request("GET", "/user"), "find your account")
    }

    /// Every repo the signed-in account owns or collaborates on, private ones included,
    /// most recently pushed first (GET /user/repos, all pages).
    public func userRepos() async throws -> [GitHubRepo] {
        var all: [GitHubRepo] = []
        var page = 1
        while page <= 20 {
            let r = try await request("GET", "/user/repos?affiliation=owner,collaborator&sort=pushed&direction=desc&per_page=100&page=\(page)")
            let batch = try Self.decode([GitHubRepo].self, r, "list your repositories")
            all += batch
            let link = r.header("link") ?? ""
            if batch.count < 100 || !link.contains("rel=\"next\"") { break }
            page += 1
        }
        return all
    }

    /// nil when the repo doesn't exist (or isn't shared with Rocket).
    public func repo(owner: String, name: String) async throws -> GitHubRepo? {
        let r = try await request("GET", "/repos/\(owner)/\(name)")
        if r.status == 404 { return nil }
        return try Self.decode(GitHubRepo.self, r, "read the repository")
    }

    /// Why GitHub wouldn't make a repo, with GitHub's own status and words (shown to the owner).
    public struct RepoCreationError: Error, Equatable, Sendable {
        public enum Reason: Equatable, Sendable { case notAllowed, nameTaken, other }
        public var reason: Reason
        public var name: String
        public var status: Int
        public var githubMessage: String

        public var friendly: FriendlyError {
            switch reason {
            case .notAllowed:
                return FriendlyError("GitHub won't let Rocket create \(name) (HTTP \(status): \(githubMessage)). Your GitHub App needs the “Repository creation” permission set to Read and write, and you need to accept the updated permissions.",
                                     action: "Show me how", detail: "HTTP \(status): \(githubMessage)")
            case .nameTaken:
                return FriendlyError("\(name) already exists on your GitHub account, but Rocket's GitHub App can't see it (HTTP \(status): \(githubMessage)). Add it to the app's repository list.",
                                     action: "Show me how", detail: "HTTP \(status): \(githubMessage)")
            case .other:
                return FriendlyError("GitHub couldn't create \(name) (HTTP \(status): \(githubMessage)).", action: "Try again", detail: "HTTP \(status): \(githubMessage)")
            }
        }
    }

    public func createPrivateRepo(name: String, description: String) async throws -> GitHubRepo {
        let r = try await request("POST", "/user/repos", body: [
            "name": name, "private": true, "auto_init": true, "description": description,
        ])
        if r.ok, let repo = try? JSONCoding.decoder.decode(GitHubRepo.self, from: r.body) { return repo }
        let msg = Self.githubMessage(r)
        if r.status == 422 && msg.lowercased().contains("already exists") { throw RepoCreationError(reason: .nameTaken, name: name, status: r.status, githubMessage: msg) }
        if r.status == 403 || r.status == 404 { throw RepoCreationError(reason: .notAllowed, name: name, status: r.status, githubMessage: msg) }
        throw RepoCreationError(reason: .other, name: name, status: r.status, githubMessage: msg)
    }

    /// The public repo for published apps (<login>.github.io): GitHub serves it as a website by itself.
    public func createPublicRepo(name: String, description: String) async throws -> GitHubRepo {
        let r = try await request("POST", "/user/repos", body: [
            "name": name, "private": false, "auto_init": true, "description": description,
        ])
        if r.ok, let repo = try? JSONCoding.decoder.decode(GitHubRepo.self, from: r.body) { return repo }
        let msg = Self.githubMessage(r)
        if r.status == 422 && msg.lowercased().contains("already exists") { throw RepoCreationError(reason: .nameTaken, name: name, status: r.status, githubMessage: msg) }
        if r.status == 403 || r.status == 404 { throw RepoCreationError(reason: .notAllowed, name: name, status: r.status, githubMessage: msg) }
        throw RepoCreationError(reason: .other, name: name, status: r.status, githubMessage: msg)
    }

    /// Turns GitHub Pages on for a repo's main branch (a <login>.github.io repo usually has it on already).
    public func enablePages(owner: String, repo: String, branch: String = "main") async throws {
        _ = try await request("POST", "/repos/\(owner)/\(repo)/pages", body: ["source": ["branch": branch, "path": "/"]])
    }

    /// A new branch with no history and only the given files, using GitHub's git data API.
    /// Needs only Contents: Read and write, so it works when repository creation isn't allowed.
    public func createOrphanBranch(owner: String, repo: String, branch: String, files: [String: String], message: String) async throws {
        let tree = files.sorted { $0.key < $1.key }.map { ["path": $0.key, "mode": "100644", "type": "blob", "content": $0.value] }
        struct Sha: Decodable { var sha: String }
        let t = try Self.decode(Sha.self, try await request("POST", "/repos/\(owner)/\(repo)/git/trees", body: ["tree": tree]), "start the project")
        let c = try Self.decode(Sha.self, try await request("POST", "/repos/\(owner)/\(repo)/git/commits",
                                                            body: ["message": message, "tree": t.sha, "parents": [String]()]), "start the project")
        let r = try await request("POST", "/repos/\(owner)/\(repo)/git/refs", body: ["ref": "refs/heads/\(branch)", "sha": c.sha])
        guard r.ok else {
            throw FriendlyError("GitHub couldn't start the project (HTTP \(r.status): \(Self.githubMessage(r))).", detail: "HTTP \(r.status): \(Self.githubMessage(r))")
        }
    }

    public func branchExists(owner: String, repo: String, branch: String) async throws -> Bool {
        let r = try await request("GET", "/repos/\(owner)/\(repo)/branches/\(branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch)")
        return r.ok
    }

    public func renameRepo(owner: String, name: String, to newName: String) async throws -> GitHubRepo {
        try Self.decode(GitHubRepo.self, try await request("PATCH", "/repos/\(owner)/\(name)", body: ["name": newName]), "rename the repository")
    }

    /// "Delete project" archives the repo (rule 50). A real delete is a separate confirmed action.
    public func setArchived(owner: String, name: String, _ archived: Bool) async throws {
        let r = try await request("PATCH", "/repos/\(owner)/\(name)", body: ["archived": archived])
        guard r.ok else { throw FriendlyError("GitHub couldn't archive the project.", detail: r.text) }
    }

    public func userRepoNames() async throws -> Set<String> {
        var names = Set<String>()
        var page = 1
        while page < 20 {
            let r = try await request("GET", "/user/repos?per_page=100&page=\(page)&affiliation=owner")
            let repos = try Self.decode([GitHubRepo].self, r, "list your repositories")
            repos.forEach { names.insert($0.name.lowercased()) }
            if repos.count < 100 { break }
            page += 1
        }
        return names
    }

    /// Every repository this sign-in reaches, as "owner/name": your own, ones you collaborate on, your
    /// organisations', and every repository Rocket's GitHub App installations were given. Private ones included.
    public func reachableRepos() async throws -> [String] {
        struct R: Decodable { var fullName: String }
        var out: [String] = []
        var page = 1
        while page <= 30 {
            let r = try await request("GET", "/user/repos?per_page=100&page=\(page)&affiliation=owner,collaborator,organization_member&sort=updated")
            let repos = try Self.decode([R].self, r, "list your repositories")
            out += repos.map(\.fullName)
            if repos.count < 100 { break }
            page += 1
        }
        let ir = try await request("GET", "/user/installations?per_page=100")
        struct I: Decodable { struct Inst: Decodable { var id: Int }; var installations: [Inst] }
        struct L: Decodable { var repositories: [R] }
        for inst in (try? JSONCoding.decoder.decode(I.self, from: ir.body))?.installations ?? [] {
            var p = 1
            while p <= 30 {
                let r = try await request("GET", "/user/installations/\(inst.id)/repositories?per_page=100&page=\(p)")
                guard let l = try? JSONCoding.decoder.decode(L.self, from: r.body) else { break }
                out += l.repositories.map(\.fullName)
                if l.repositories.count < 100 { break }
                p += 1
            }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.lowercased()).inserted }
    }

    // MARK: Files (the Contents API, used by the phone only when no build computer holds the lease)

    public func getFile(owner: String, repo: String, path: String, ref: String? = nil) async throws -> GitHubFile? {
        var p = "/repos/\(owner)/\(repo)/contents/\(Self.encodePath(path))"
        if let ref, !ref.isEmpty { p += "?ref=\(ref.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ref)" }
        let r = try await request("GET", p)
        if r.status == 404 { return nil }
        struct C: Decodable { var sha: String; var content: String?; var encoding: String? }
        let c = try Self.decode(C.self, r, "read \(path)")
        let b64 = (c.content ?? "").replacingOccurrences(of: "\n", with: "")
        return GitHubFile(path: path, sha: c.sha, content: Data(base64Encoded: b64) ?? Data())
    }

    /// Lists one folder of a repo (folders first, then files, by name). `ref` picks a branch.
    public func listDirectory(owner: String, repo: String, path: String = "", ref: String? = nil) async throws -> [RepoEntry] {
        let clean = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var p = "/repos/\(owner)/\(repo)/contents" + (clean.isEmpty ? "" : "/\(Self.encodePath(clean))")
        if let ref, !ref.isEmpty { p += "?ref=\(ref.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ref)" }
        let r = try await request("GET", p)
        if r.status == 404 { return [] }
        return RepoEntry.sorted(try Self.decode([RepoEntry].self, r, "list \(clean.isEmpty ? "the project" : clean)"))
    }

    @discardableResult
    public func putFile(owner: String, repo: String, path: String, content: Data, message: String, sha: String?, branch: String? = nil) async throws -> String {
        var body: [String: Any] = ["message": message, "content": content.base64EncodedString()]
        if let sha { body["sha"] = sha }
        if let branch, !branch.isEmpty { body["branch"] = branch }
        let r = try await request("PUT", "/repos/\(owner)/\(repo)/contents/\(Self.encodePath(path))", body: body)
        if r.status == 409 || r.status == 422 && r.text.contains("sha") { throw ConflictError() }
        struct P: Decodable { struct C: Decodable { var sha: String }; var content: C }
        return try Self.decode(P.self, r, "save \(path)").content.sha
    }

    public struct ConflictError: Error {}

    /// Read, change, write with the file's sha; on a conflict re-read and re-apply the change (rule 43).
    public func update<T: Codable>(_ type: T.Type, owner: String, repo: String, path: String, message: String,
                                   initial: @autoclosure () -> T, change: (inout T) -> Void) async throws -> T {
        for _ in 0..<4 {
            let existing = try await getFile(owner: owner, repo: repo, path: path)
            var value: T = try existing.map { try JSONCoding.decoder.decode(T.self, from: $0.content) } ?? initial()
            change(&value)
            do {
                try await putFile(owner: owner, repo: repo, path: path, content: try JSONCoding.encoder.encode(value),
                                  message: message, sha: existing?.sha)
                return value
            } catch is ConflictError {
                continue
            }
        }
        throw FriendlyError("Another save got there first and Rocket couldn't merge it.", action: "Try again")
    }

    // MARK: Permission check (rule 50)

    public func permissions(kind: String) async throws -> TokenPermissions {
        let r = try await request("GET", "/user")
        if kind == "pat" {
            let scopes = (r.header("x-oauth-scopes") ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let admin = scopes.contains { $0 == "repo" || $0 == "delete_repo" || $0.hasPrefix("admin:") }
            return TokenPermissions(kind: kind, canAdministerRepos: admin || scopes.isEmpty,
                                    summary: scopes.isEmpty ? ["Fine-grained token (permissions not listed by GitHub)"] : scopes)
        }
        let ir = try await request("GET", "/user/installations")
        struct I: Decodable { struct Inst: Decodable { var permissions: [String: String] }; var installations: [Inst] }
        let inst = try Self.decode(I.self, ir, "check Rocket's GitHub App")
        var perms: [String: String] = [:]
        for i in inst.installations { for (k, v) in i.permissions { perms[k] = v } }
        let admin = perms["administration"] == "write"
        return TokenPermissions(kind: kind, canAdministerRepos: admin,
                                summary: perms.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })
    }

    /// With "only selected repositories", the phone adds each new repo to the installation (rule 50).
    public func addRepoToInstallations(repoId: Int) async throws {
        let ir = try await request("GET", "/user/installations")
        struct I: Decodable { struct Inst: Decodable { var id: Int; var repositorySelection: String? }; var installations: [Inst] }
        guard let inst = try? JSONCoding.decoder.decode(I.self, from: ir.body) else { return }
        for i in inst.installations where i.repositorySelection == "selected" {
            _ = try await request("PUT", "/user/installations/\(i.id)/repositories/\(repoId)")
        }
    }
}
