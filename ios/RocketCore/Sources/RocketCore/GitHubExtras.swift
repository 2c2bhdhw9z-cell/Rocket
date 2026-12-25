import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct GitHubEntry: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var name: String
    public var path: String
    public var type: String
    public var size: Int?
    public var sha: String
    public var id: String { path }
    public var isDir: Bool { type == "dir" }
}

public struct GitHubRelease: Codable, Equatable, Sendable {
    public var id: Int
    public var tagName: String
    public var uploadUrl: String
    public var assets: [GitHubAsset]?
}

public struct GitHubAsset: Codable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var size: Int
    public var browserDownloadUrl: String?
}

extension GitHubAPI {
    /// Percent-encode each path segment for the Contents API.
    static func encodePath(_ path: String) -> String {
        path.split(separator: "/").map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? String($0) }.joined(separator: "/")
    }

    /// One folder's entries (code view, threads, specs). Empty when it doesn't exist.
    public func listDirectory(owner: String, repo: String, path: String) async throws -> [GitHubEntry] {
        let r = try await request("GET", "/repos/\(owner)/\(repo)/contents/\(Self.encodePath(path))")
        if r.status == 404 { return [] }
        return try Self.decode([GitHubEntry].self, r, "list \(path)")
    }

    /// The project repo's "canvas" release, made on first use (rule 30).
    public func canvasRelease(owner: String, repo: String) async throws -> GitHubRelease {
        let r = try await request("GET", "/repos/\(owner)/\(repo)/releases/tags/canvas")
        if r.ok { return try Self.decode(GitHubRelease.self, r, "read the canvas release") }
        let c = try await request("POST", "/repos/\(owner)/\(repo)/releases", body: [
            "tag_name": "canvas", "name": "Canvas", "body": "Files on this project's Rocket Canvas. Not part of the app.",
            "draft": false, "prerelease": true,
        ])
        return try Self.decode(GitHubRelease.self, c, "make the canvas release")
    }

    /// Upload one file as a release asset (under 2 GiB).
    public func uploadAsset(release: GitHubRelease, name: String, data: Data, contentType: String) async throws -> GitHubAsset {
        let base = release.uploadUrl.components(separatedBy: "{").first ?? release.uploadUrl
        let safe = name.replacingOccurrences(of: "/", with: "-")
        let unique = "\(Int(Date().timeIntervalSince1970))-\(safe)"
        guard var comps = URLComponents(string: base) else { throw FriendlyError("GitHub gave a bad upload address.") }
        comps.queryItems = [URLQueryItem(name: "name", value: unique)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.httpBody = data
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 600
        let r = try await transport.send(req)
        return try Self.decode(GitHubAsset.self, r, "upload \(name)")
    }

    /// The time-limited `_live` dump release for one app (replaced on each Publish; never committed).
    public func liveBackupRelease(owner: String, repo: String, appId: String) async throws -> GitHubRelease {
        let tag = LiveBackup.tag(appId: appId)
        let r = try await request("GET", "/repos/\(owner)/\(repo)/releases/tags/\(tag)")
        if r.ok { return try Self.decode(GitHubRelease.self, r, "read the live backup") }
        let c = try await request("POST", "/repos/\(owner)/\(repo)/releases", body: [
            "tag_name": tag, "name": "Live database backup",
            "body": "Encrypted dump of this app's live database. Replaced on each Publish. Not part of the app.",
            "draft": false, "prerelease": true,
        ])
        return try Self.decode(GitHubRelease.self, c, "make the live backup")
    }

    /// Removes a release asset (so each Publish leaves only the latest `_live` dump).
    public func deleteAsset(owner: String, repo: String, id: Int) async throws {
        _ = try await request("DELETE", "/repos/\(owner)/\(repo)/releases/assets/\(id)")
    }

    /// Download an asset's bytes (signed redirect).
    public func downloadAsset(owner: String, repo: String, id: String) async throws -> Data {
        var req = URLRequest(url: URL(string: base.absoluteString + "/repos/\(owner)/\(repo)/releases/assets/\(id)")!)
        req.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let r = try await transport.send(req)
        guard r.ok else { throw FriendlyError("GitHub couldn't send that file.", detail: "HTTP \(r.status)") }
        return r.body
    }

    /// Code view save (step 7): one file through the Contents API makes one commit, a checkpoint.
    @discardableResult
    public func saveCode(owner: String, repo: String, path: String, text: String, sha: String?, message: String, branch: String? = nil) async throws -> String {
        try await putFile(owner: owner, repo: repo, path: path, content: Data(text.utf8), message: message, sha: sha, branch: branch)
    }
}

extension RocketDataRepo {
    public func canvas(_ slug: String) async throws -> Canvas {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/\(slug)/canvas.json") else { return Canvas() }
        return (try? JSONCoding.decoder.decode(Canvas.self, from: f.content)) ?? Canvas()
    }

    @discardableResult
    public func updateCanvas(_ slug: String, _ message: String, _ change: (inout Canvas) -> Void) async throws -> Canvas {
        try await api.update(Canvas.self, owner: owner, repo: Self.name, path: "projects/\(slug)/canvas.json", message: message, initial: Canvas(), change: change)
    }

    public func integrations() async throws -> IntegrationsFile {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "integrations.json") else { return IntegrationsFile() }
        return (try? JSONCoding.decoder.decode(IntegrationsFile.self, from: f.content)) ?? IntegrationsFile()
    }

    @discardableResult
    public func updateIntegrations(_ message: String, _ change: (inout IntegrationsFile) -> Void) async throws -> IntegrationsFile {
        try await api.update(IntegrationsFile.self, owner: owner, repo: Self.name, path: "integrations.json", message: message, initial: IntegrationsFile(), change: change)
    }

    public func switches(_ slug: String) async throws -> ProjectSwitches {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/\(slug)/switches.json") else { return ProjectSwitches() }
        return (try? JSONCoding.decoder.decode(ProjectSwitches.self, from: f.content)) ?? ProjectSwitches()
    }

    @discardableResult
    public func updateSwitches(_ slug: String, _ change: (inout ProjectSwitches) -> Void) async throws -> ProjectSwitches {
        try await api.update(ProjectSwitches.self, owner: owner, repo: Self.name, path: "projects/\(slug)/switches.json", message: "rocket: switches \(slug)", initial: ProjectSwitches(), change: change)
    }

    public func appData(_ slug: String) async throws -> AppDataConfig {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/\(slug)/supabase.json") else { return AppDataConfig() }
        return (try? JSONCoding.decoder.decode(AppDataConfig.self, from: f.content)) ?? AppDataConfig()
    }

    @discardableResult
    public func updateAppData(_ slug: String, _ change: (inout AppDataConfig) -> Void) async throws -> AppDataConfig {
        try await api.update(AppDataConfig.self, owner: owner, repo: Self.name, path: "projects/\(slug)/supabase.json", message: "rocket: app data \(slug)", initial: AppDataConfig(), change: change)
    }

    public func chats(_ slug: String) async throws -> ChatsFile {
        guard let f = try await api.getFile(owner: owner, repo: Self.name, path: "projects/\(slug)/chats.json") else { return ChatsFile() }
        var file = (try? JSONCoding.decoder.decode(ChatsFile.self, from: f.content)) ?? ChatsFile()
        let gone = Set(try await deleted().chats)
        file.chats.removeAll { gone.contains($0.id) }
        return file
    }

    /// A thread's messages from threads/<id>/<n>.jsonl, oldest first (chat history sync).
    public func thread(_ id: String) async throws -> [ChatMessage] {
        if try await deleted().chats.contains(id) { return [] }
        let files = try await api.listDirectory(owner: owner, repo: Self.name, path: "threads/\(id)")
            .filter { $0.name.hasSuffix(".jsonl") }
            .sorted { (Int($0.name.dropLast(6)) ?? 0) < (Int($1.name.dropLast(6)) ?? 0) }
        var out: [ChatMessage] = []
        for f in files {
            guard let file = try await api.getFile(owner: owner, repo: Self.name, path: f.path) else { continue }
            out += ChatLines.parse(file.content, threadId: id)
        }
        // A message sent again with "Try again" could be logged more than once: show it once.
        var seen = Set<String>()
        return out.filter { seen.insert($0.id).inserted }
    }
}

public enum ChatLines {
    /// Tolerant JSONL parsing: a bad line is skipped, never the whole thread.
    public static func parse(_ data: Data, threadId: String) -> [ChatMessage] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            guard var m = try? JSONCoding.decoder.decode(ChatMessage.self, from: Data(line.utf8)) else { return nil }
            if m.threadId.isEmpty { m.threadId = threadId }
            return m
        }
    }

    /// The same lines as Rocket's computer sends them (GET /threads/:id, already read as JSON), each message once.
    public static func parse(rows: [Any], threadId: String) -> [ChatMessage] {
        let lines = rows.compactMap { row in
            JSONSerialization.isValidJSONObject(row) ? (try? JSONSerialization.data(withJSONObject: row)).map { String(decoding: $0, as: UTF8.self) } : nil
        }
        var seen = Set<String>()
        return parse(Data(lines.joined(separator: "\n").utf8), threadId: threadId).filter { seen.insert($0.id).inserted }
    }
}
