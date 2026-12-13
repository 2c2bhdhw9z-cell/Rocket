import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

/// rocket-data in memory: the contents API and the git data API over one set of files.
final class MemoryGitHub: HTTPTransport, @unchecked Sendable {
    var files: [String: Data] = [:]
    var head = 1
    var staged: [String: [String: Data]] = [:]
    let lock = NSLock()
    func sha(_ d: Data) -> String { String(d.hashValue, radix: 16) }
    func send(_ r: URLRequest) async throws -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        let p = r.url!.path, m = r.httpMethod ?? "GET"
        let body = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        func ok(_ o: Any, _ s: Int = 200) -> HTTPResponse { HTTPResponse(status: s, headers: [:], body: try! JSONSerialization.data(withJSONObject: o)) }
        let base = "/repos/me/rocket-data"
        if m == "GET", p == base { return ok(["default_branch": "main"]) }
        if p == base + "/git/ref/heads/main" { return ok(["object": ["sha": "c\(head)"]]) }
        if p.hasPrefix(base + "/git/commits/c") { return ok(["tree": ["sha": "t\(head)"]]) }
        if m == "GET", p.hasPrefix(base + "/git/trees/") { return ok(["tree": files.keys.sorted().map { ["path": $0, "type": "blob"] }]) }
        if m == "POST", p == base + "/git/trees" {
            var next = files
            for e in body?["tree"] as? [[String: Any]] ?? [] where e["sha"] is NSNull { next[e["path"] as! String] = nil }
            staged["t-new"] = next
            return ok(["sha": "t-new"], 201)
        }
        if m == "POST", p == base + "/git/commits" { return ok(["sha": "c-new"], 201) }
        if m == "PATCH", p == base + "/git/refs/heads/main" { files = staged["t-new"] ?? files; head += 1; return ok(["object": ["sha": "c\(head)"]]) }
        if p.hasPrefix(base + "/contents/") {
            let path = String(p.dropFirst((base + "/contents/").count))
            if m == "GET" {
                if let d = files[path] { return ok(["sha": sha(d), "content": d.base64EncodedString(), "encoding": "base64"]) }
                let kids = files.keys.filter { $0.hasPrefix(path + "/") }.sorted()
                if kids.isEmpty { return ok(["message": "Not Found"], 404) }
                return ok(kids.map { ["name": String($0.split(separator: "/").last!), "path": $0, "type": "file", "sha": sha(files[$0]!)] })
            }
            if m == "PUT" {
                if let cur = files[path], body?["sha"] as? String != sha(cur) { return ok(["message": "sha does not match"], 409) }
                let d = Data(base64Encoded: body?["content"] as? String ?? "") ?? Data()
                files[path] = d; head += 1
                return ok(["content": ["sha": sha(d)]], 201)
            }
        }
        return ok(["message": "nope"], 404)
    }
    func json<T: Encodable>(_ path: String, _ v: T) { files[path] = try! JSONCoding.encoder.encode(v) }
}

final class DeleteSticksTests: XCTestCase {
    func seeded() -> MemoryGitHub {
        let gh = MemoryGitHub()
        gh.json("projects/index.json", ProjectsIndex(projects: [Project(slug: "garden", name: "Garden", repo: "me/rocket-p-garden"),
                                                                Project(slug: "shop", name: "Shop", repo: "me/rocket-p-shop")]))
        gh.json("projects/garden/chats.json", ChatsFile(chats: [ChatThread(id: "garden-2", projectSlug: "garden", title: "Second")]))
        gh.json("projects/shop/chats.json", ChatsFile(chats: [ChatThread(id: "shop-2", projectSlug: "shop", title: "Colours")]))
        gh.files["projects/garden/roadmap.json"] = Data("{}".utf8)
        gh.files["threads/garden/1.jsonl"] = Data("{}\n".utf8)
        gh.files["threads/garden-2/1.jsonl"] = Data("{}\n".utf8)
        gh.files["threads/shop-2/1.jsonl"] = Data(#"{"id":"m1","role":"owner","text":"blue"}"#.utf8 + Data("\n".utf8))
        return gh
    }

    func testDeletedProjectStaysGoneAfterRefreshRelaunchAndAStaleWrite() async throws {
        let gh = seeded()
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        let left = try await repo.removeProject("garden", chatIds: ["garden", "garden-2"])
        XCTAssertEqual(left.projects.map(\.slug), ["shop"])
        XCTAssertFalse(gh.files.keys.contains { $0.hasPrefix("projects/garden/") || $0.hasPrefix("threads/garden") })

        // Refresh: read again from GitHub.
        let v1 = try await repo.projects().projects.map(\.slug)
        XCTAssertEqual(v1, ["shop"])

        // Something with an old copy writes the project back (a stale build computer, an old phone).
        gh.json("projects/index.json", ProjectsIndex(projects: [Project(slug: "garden", name: "Garden", repo: "me/rocket-p-garden"),
                                                                Project(slug: "shop", name: "Shop", repo: "me/rocket-p-shop")]))
        gh.json("projects/garden/chats.json", ChatsFile(chats: [ChatThread(id: "garden-2", projectSlug: "garden", title: "Second")]))

        // Relaunch: a brand new connection still leaves it out.
        let again = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        let v2 = try await again.projects().projects.map(\.slug)
        XCTAssertEqual(v2, ["shop"])
        let v3 = try await again.thread("garden-2").isEmpty
        XCTAssertTrue(v3)
    }

    func testDeletedChatStaysGone() async throws {
        let gh = seeded()
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        XCTAssertNotNil(gh.files["threads/shop-2/1.jsonl"])
        try await repo.removeChat("shop", id: "shop-2")
        XCTAssertNil(gh.files["threads/shop-2/1.jsonl"])
        let v5 = try await repo.chats("shop").chats.map(\.id)
        XCTAssertEqual(v5, [])
        gh.json("projects/shop/chats.json", ChatsFile(chats: [ChatThread(id: "shop-2", projectSlug: "shop", title: "Colours")]))
        let again = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        let v6 = try await again.chats("shop").chats.map(\.id)
        XCTAssertEqual(v6, [])
        let v7 = try await again.deleted().chats
        XCTAssertEqual(v7, ["shop-2"])
    }

    /// Deleting the first chat (id == project slug) deletes it whole, like any other chat:
    /// its messages go, it is tombstoned, and it is never re-listed — not even by withFirst.
    func testDeletedFirstChatStaysGone() async throws {
        let gh = seeded()
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        XCTAssertNotNil(gh.files["threads/garden/1.jsonl"])
        try await repo.removeChat("garden", id: "garden")
        XCTAssertNil(gh.files["threads/garden/1.jsonl"])
        let gone = try await repo.deleted().chats
        XCTAssertEqual(gone, ["garden"])
        let chats = try await repo.chats("garden").chats.map(\.id)
        XCTAssertEqual(chats, ["garden-2"])  // the other chat stays
        // Relaunch: a stale chats.json that lists it again still leaves it out, and
        // withFirst must not re-add a tombstoned first chat.
        gh.json("projects/garden/chats.json", ChatsFile(chats: [ChatThread(id: "garden", projectSlug: "garden", title: "First chat")]))
        let again = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        let againChats = try await again.chats("garden").chats.map(\.id)
        XCTAssertEqual(againChats, [])
        let first = try await again.chats("garden")
        XCTAssertEqual(first.withFirst("garden", deleted: ["garden"]).map(\.id), [])
        let threadCount = try await again.thread("garden").count
        XCTAssertEqual(threadCount, 0)
        // A first chat that was NOT deleted still appears, as before.
        XCTAssertEqual(ChatsFile().withFirst("garden").map(\.id), ["garden"])
    }

    func testAPendingDeleteSurvivesARelaunchAndRunsThen() async throws {
        let d = UserDefaults(suiteName: "pending-\(UUID().uuidString)")!
        PendingDeletes.save([PendingDelete(kind: "project", slug: "garden", chatIds: ["garden", "garden-2"], name: "Garden", due: Date().addingTimeInterval(5))], d)
        // The app was closed inside the Undo window; next launch reads the list back.
        let list = PendingDeletes.load(d)
        XCTAssertEqual(PendingDeletes.hiddenProjects(list), ["garden"])
        let gh = seeded()
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        let notYet = await PendingDeletes.run(list, repo: repo)
        XCTAssertEqual(notYet.left.count, 1)
        let done = await PendingDeletes.run(list, repo: repo, all: true)
        XCTAssertTrue(done.left.isEmpty && done.errors.isEmpty)
        let v8 = try await repo.projects().projects.map(\.slug)
        XCTAssertEqual(v8, ["shop"])
    }

    func testAFailedDeleteIsKeptAndReported() async throws {
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: FakeGitData()), owner: "nobody")
        let r = await PendingDeletes.run([PendingDelete(kind: "chat", slug: "s", chatId: "s-2", name: "x", due: .distantPast)], repo: repo)
        XCTAssertEqual(r.left.count, 1)
        XCTAssertEqual(r.errors.count, 1)
    }

    func testANewProjectNeverReusesADeletedName() async throws {
        let gh = seeded()
        let repo = RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me")
        try await repo.markDeleted(projects: ["garden"])
        let v9 = try await repo.deleted().projects
        XCTAssertEqual(v9, ["garden"])
    }
}
