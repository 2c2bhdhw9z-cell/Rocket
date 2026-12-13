import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Search skills.sh, the public skills directory, then turn a result into the github.com
/// folder link the existing review-before-install step reads.
public struct SkillsDirectory: Sendable {
    public struct Hit: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var source: String // "owner/repo"
        public var skillId: String
        public var name: String
        public var installs: Int
        public init(id: String, source: String, skillId: String, name: String, installs: Int) {
            self.id = id; self.source = source; self.skillId = skillId; self.name = name; self.installs = installs
        }
    }

    public var transport: HTTPTransport
    public init(transport: HTTPTransport = URLSessionTransport()) { self.transport = transport }

    /// skills.sh answers at most 200 rows and has no next page, so the default asks for all of them.
    public func search(_ query: String, limit: Int = 200) async throws -> [Hit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        var c = URLComponents(string: "https://skills.sh/api/search")!
        c.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "limit", value: String(limit))]
        var req = URLRequest(url: c.url!)
        req.setValue("rocket-ios", forHTTPHeaderField: "User-Agent")
        let r = try await transport.send(req)
        guard r.status == 200 else { throw FriendlyError("skills.sh didn't answer just now.", detail: "status \(r.status)") }
        return Self.parse(r.body)
    }

    /// "194.3K installs", "1.2M installs", "812 installs", "1 install".
    public static func installsLabel(_ n: Int) -> String {
        func short(_ v: Double, _ unit: String) -> String {
            let r = (v * 10).rounded() / 10
            return (r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)) + unit
        }
        let text: String
        if n >= 999_950 { text = short(Double(n) / 1_000_000, "M") }
        else if n >= 1000 { text = short(Double(n) / 1000, "K") }
        else { text = String(n) }
        return text + (n == 1 ? " install" : " installs")
    }

    /// Drops the directory's duplicate rows and anything without a GitHub owner/repo.
    public static func parse(_ body: Data) -> [Hit] {
        struct Row: Decodable { var id: String; var source: String?; var skillId: String?; var name: String?; var installs: Int?; var isDuplicate: Bool? }
        struct Page: Decodable { var skills: [Row] }
        guard let page = try? JSONDecoder().decode(Page.self, from: body) else { return [] }
        let repo = try! NSRegularExpression(pattern: "^[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}$")
        return page.skills.compactMap { row in
            guard row.isDuplicate != true, let src = row.source, let sid = row.skillId, !sid.isEmpty,
                  repo.firstMatch(in: src, range: NSRange(src.startIndex..., in: src)) != nil else { return nil }
            return Hit(id: row.id, source: src, skillId: sid, name: row.name ?? sid, installs: row.installs ?? 0)
        }
    }

    /// The folder holding this skill's SKILL.md: a folder named after the skill, the shortest
    /// such path first; a repo whose root SKILL.md is the skill gives "".
    public static func folder(in paths: [String], skillId: String, repoName: String) -> String? {
        let skills = paths.filter { $0 == "SKILL.md" || $0.hasSuffix("/SKILL.md") }
        var named: [String] = []
        for path in skills where path != "SKILL.md" {
            let dir = String(path.dropLast("/SKILL.md".count))
            let last = dir.split(separator: "/").last.map(String.init) ?? ""
            if last.lowercased() == skillId.lowercased() { named.append(dir) }
        }
        named.sort { $0.count < $1.count }
        if let best = named.first { return best }
        if skills.contains("SKILL.md"), repoName.lowercased() == skillId.lowercased() || skills.count == 1 { return "" }
        return nil
    }
}

extension GitHubAPI {
    /// github.com link to the folder of a skills.sh result, for the review step.
    public func skillFolderLink(_ hit: SkillsDirectory.Hit) async throws -> String {
        let parts = hit.source.split(separator: "/").map(String.init)
        guard parts.count == 2 else { throw FriendlyError("That skill's address looks wrong.") }
        struct Repo: Decodable { var default_branch: String }
        struct Tree: Decodable { struct Item: Decodable { var path: String; var type: String }; var tree: [Item] }
        let info = try await request("GET", "/repos/\(parts[0])/\(parts[1])")
        guard info.status == 200, let repo = try? JSONDecoder().decode(Repo.self, from: info.body) else {
            throw FriendlyError("GitHub couldn't find \(hit.source).", detail: info.text)
        }
        let branch = repo.default_branch
        let t = try await request("GET", "/repos/\(parts[0])/\(parts[1])/git/trees/\(branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch)?recursive=1")
        guard t.status == 200, let tree = try? JSONDecoder().decode(Tree.self, from: t.body) else {
            throw FriendlyError("GitHub couldn't list \(hit.source).", detail: t.text)
        }
        guard let folder = SkillsDirectory.folder(in: tree.tree.filter { $0.type == "blob" }.map(\.path), skillId: hit.skillId, repoName: parts[1]) else {
            throw FriendlyError("Rocket couldn't find \(hit.name)'s SKILL.md in \(hit.source).")
        }
        return folder.isEmpty ? "https://github.com/\(hit.source)" : "https://github.com/\(hit.source)/tree/\(branch)/\(folder)"
    }
}
