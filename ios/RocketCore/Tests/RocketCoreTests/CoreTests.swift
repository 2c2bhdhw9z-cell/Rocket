import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class AccentTests: XCTestCase {
    func testHexRoundTrip() {
        XCTAssertEqual(RGB(hex: "#FF5C93")?.hex, "#FF5C93")
        XCTAssertNil(RGB(hex: "nope"))
    }

}

final class SlugTests: XCTestCase {
    func testSlug() {
        XCTAssertEqual(Slug.make("My Club App!"), "my-club-app")
        XCTAssertEqual(Slug.make("  Café  Ünïcode "), "cafe-unicode")
        XCTAssertEqual(Slug.make("🔥🔥"), "app")
        XCTAssertEqual(Slug.repoName(for: "x"), "rocket-p-x")
    }

    func testUnique() {
        XCTAssertEqual(Slug.uniqueRepoName(base: "rocket-p-a", taken: []), "rocket-p-a")
        XCTAssertEqual(Slug.uniqueRepoName(base: "rocket-p-a", taken: ["rocket-p-a", "rocket-p-a-2"]), "rocket-p-a-3")
    }
}

final class CompactionTests: XCTestCase {
    func testPoint() {
        // 200k context, 16k reply: min(165,600, 150,000, 120,000)
        XCTAssertEqual(Compaction.point(context: 200_000, replyBudget: 16_000), 160_000)
        // 128k default: min((128000-8000)*0.9=108000, 96000, 120000)
        XCTAssertEqual(Compaction.point(context: nil, replyBudget: 8_000), 102_400)
        XCTAssertEqual(Compaction.point(context: 32_000, replyBudget: 4_000), 25_200)
        XCTAssertFalse(Compaction.canBuild(context: 32_000))
        XCTAssertTrue(Compaction.canBuild(context: 64_000))
        XCTAssertEqual(Compaction.protectedBudget(point: 100_000), 35_000)
        XCTAssertEqual(Compaction.meterFill(used: 50, point: 100), 0.5)
    }
}

final class SpendingTests: XCTestCase {
    func testCost() {
        let p = ModelPrice(input: 3, output: 15, cacheWrite: 3.75, cacheRead: 0.3)
        let c = Spending.cost(TokenUsage(input: 1_000_000, output: 100_000, cacheWrite: 0, cacheRead: 1_000_000), p)
        XCTAssertEqual(c, 3 + 1.5 + 0.3, accuracy: 1e-9)
        XCTAssertFalse(p.isApproximate)
        XCTAssertTrue(ModelPrice(input: 1, output: 2).isApproximate)
    }

    func testMonthKey() {
        // 2026-12-01 03:00 UTC is still November in New York.
        let d = ISO8601DateFormatter().date(from: "2026-12-01T03:00:00Z")!
        XCTAssertEqual(Spending.monthKey(d, timeZone: "America/New_York"), "2026-11")
        XCTAssertEqual(Spending.monthKey(d, timeZone: "UTC"), "2026-12")
    }
}

final class SafetyTests: XCTestCase {
    func testURLs() {
        XCTAssertNil(URLSafety.check("https://api.oneprovider.dev/v1"))
        XCTAssertNotNil(URLSafety.check("http://api.oneprovider.dev/v1"))
        XCTAssertNotNil(URLSafety.check("https://127.0.0.1/v1"))
        XCTAssertNotNil(URLSafety.check("https://192.168.1.4"))
        XCTAssertNotNil(URLSafety.check("https://169.254.169.254/latest"))
        XCTAssertNotNil(URLSafety.check("https://localhost:8080"))
        XCTAssertNotNil(URLSafety.check("https://[::1]/"))
        XCTAssertNil(URLSafety.check("https://172.32.0.1"))
    }

    func testScrub() {
        let s = SecretScrubber.scrub("my key is sk-abcdefghijklmnopqrstuvwx and ghp_abcdefghijklmnopqrstuvwxyz123")
        XCTAssertFalse(s.contains("sk-abc"))
        XCTAssertFalse(s.contains("ghp_"))
        XCTAssertTrue(SecretScrubber.containsSecret("token: abcdefghijklmnop1234"))
        XCTAssertFalse(SecretScrubber.containsSecret("make the buttons bigger please"))
    }
}

final class ProviderTests: XCTestCase {
    func testClassify() {
        let bal = #"{"error":{"type":"insufficient_balance","code":"insufficient_quota"}}"#.data(using: .utf8)!
        XCTAssertEqual(ProviderProblem.classify(status: 429, body: bal, headers: [:]), .balanceEmpty)
        let rl = #"{"error":{"type":"rate_limit_error"}}"#.data(using: .utf8)!
        XCTAssertEqual(ProviderProblem.classify(status: 429, body: rl, headers: ["Retry-After": "7"]), .rateLimited(retryAfter: 7))
        let exp = #"{"error":{"message":"API key expired"}}"#.data(using: .utf8)!
        XCTAssertEqual(ProviderProblem.classify(status: 403, body: exp, headers: [:]), .keyExpired)
        XCTAssertNil(ProviderProblem.classify(status: 200, body: Data(), headers: [:]))
    }

    func testCatalogParse() {
        let j = #"{"data":[{"id":"a","context_length":200000,"pricing":{"prompt":"0.000003","completion":"0.000015"}},{"id":"b"}]}"#
        let m = ModelCatalog.parse(j.data(using: .utf8)!)
        XCTAssertEqual(m.count, 2)
        XCTAssertEqual(m[0].contextLength, 200_000)
        XCTAssertEqual(m[0].price!.input, 3, accuracy: 1e-6)
    }
}

final class DeviceFlowTests: XCTestCase {
    func testPoll() {
        let now = Date(timeIntervalSince1970: 0)
        func p(_ s: String) -> DevicePollResult { GitHubDeviceFlow.parsePoll(s.data(using: .utf8)!, currentInterval: 5, now: now) }
        XCTAssertEqual(p(#"{"error":"authorization_pending"}"#), .pending)
        XCTAssertEqual(p(#"{"error":"slow_down"}"#), .slowDown(newInterval: 10))
        XCTAssertEqual(p(#"{"error":"slow_down","interval":15}"#), .slowDown(newInterval: 15))
        XCTAssertEqual(p(#"{"error":"expired_token"}"#), .expired)
        XCTAssertEqual(p(#"{"error":"access_denied"}"#), .denied)
        guard case .token(let t) = p(#"{"access_token":"x","expires_in":28800,"refresh_token":"r","refresh_token_expires_in":15897600}"#) else {
            return XCTFail()
        }
        XCTAssertEqual(t.expiresAt, Date(timeIntervalSince1970: 28800))
        XCTAssertFalse(t.needsRefresh(now: now))
        XCTAssertTrue(t.needsRefresh(now: Date(timeIntervalSince1970: 28800 - 100)))
    }
}

/// A fake GitHub for the read-change-write loop.
final class FakeGitHub: HTTPTransport, @unchecked Sendable {
    var files: [String: (sha: String, data: Data)] = [:]
    var conflictsLeft = 0
    var refuseCreate = false
    var branches: [String: String] = [:]   // "repo:branch" -> commit sha
    var commitParents: [String: [String]] = [:]
    var repos: Set<String> = []
    let lock = NSLock()

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        let path = request.url!.path
        let method = request.httpMethod ?? "GET"
        func json(_ o: Any, _ s: Int = 200) -> HTTPResponse {
            HTTPResponse(status: s, headers: [:], body: try! JSONSerialization.data(withJSONObject: o))
        }
        if method == "GET", path.hasPrefix("/repos/"), path.contains("/contents/") {
            let key = String(path.split(separator: "/", maxSplits: 4).last!)
            guard let f = files[key] else { return json(["message": "Not Found"], 404) }
            return json(["sha": f.sha, "content": f.data.base64EncodedString(), "encoding": "base64"])
        }
        if method == "PUT", path.contains("/contents/") {
            let key = String(path.split(separator: "/", maxSplits: 4).last!)
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            if conflictsLeft > 0 {
                conflictsLeft -= 1
                // Someone else wrote meanwhile.
                files[key] = (UUID().uuidString, try JSONCoding.encoder.encode(ProjectsIndex(projects: [Project(slug: "other", name: "Other", repo: "rocket-p-other")])))
                return json(["message": "conflict"], 409)
            }
            if (body["sha"] as? String) != files[key]?.sha { return json(["message": "sha mismatch"], 409) }
            let sha = UUID().uuidString
            files[key] = (sha, Data(base64Encoded: body["content"] as! String)!)
            return json(["content": ["sha": sha]], 201)
        }
        if method == "GET", path.hasPrefix("/repos/") {
            let name = String(path.split(separator: "/").last!)
            return repos.contains(name) ? json(["id": 1, "name": name, "full_name": "me/\(name)", "private": true, "html_url": "x"]) : json([:], 404)
        }
        if method == "POST", path.hasSuffix("/git/trees") { return json(["sha": "tree1"], 201) }
        if method == "POST", path.hasSuffix("/git/commits") {
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            commitParents["commit1"] = body["parents"] as? [String]
            return json(["sha": "commit1"], 201)
        }
        if method == "POST", path.hasSuffix("/git/refs") {
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let repo = path.split(separator: "/")[2]
            branches["\(repo):\((body["ref"] as! String).replacingOccurrences(of: "refs/heads/", with: ""))"] = body["sha"] as? String
            return json(["ref": body["ref"]!], 201)
        }
        if method == "GET", path.contains("/branches/") {
            let parts = path.split(separator: "/", maxSplits: 4)
            let key = "\(parts[2]):\(parts[4])"
            return branches[key] != nil ? json(["name": String(parts[4])]) : json(["message": "Branch not found"], 404)
        }
        if method == "POST", path == "/user/repos", refuseCreate {
            return json(["message": "Resource not accessible by integration", "documentation_url": "https://docs.github.com"], 403)
        }
        if method == "POST", path == "/user/repos" {
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let name = body["name"] as! String
            repos.insert(name)
            return json(["id": 2, "name": name, "full_name": "me/\(name)", "private": true, "html_url": "x"], 201)
        }
        if method == "GET", path == "/user/repos" {
            return json(repos.map { ["id": 3, "name": $0, "full_name": "me/\($0)", "private": true, "html_url": "x"] })
        }
        if path == "/user/installations" { return json(["installations": []]) }
        return json([:], 404)
    }
}

final class RocketDataTests: XCTestCase {
    func testProjectFallsBackToABranchOfRocketData() async throws {
        let fake = FakeGitHub()
        fake.repos.insert("rocket-data")
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        _ = try await data.bootstrap()
        fake.refuseCreate = true
        let p = try await data.createProject(name: "Scoreboard")
        XCTAssertEqual(p.repo, "rocket-data")
        XCTAssertEqual(p.branch, "project/scoreboard")
        XCTAssertEqual(fake.branches["rocket-data:project/scoreboard"], "commit1")
        XCTAssertEqual(fake.commitParents["commit1"], [], "an orphan branch: no history from rocket-data")
        let idx = try await data.projects()
        XCTAssertEqual(idx.projects.first { $0.slug == "scoreboard" }?.branch, "project/scoreboard")
        let second = try await data.createProject(name: "Scoreboard")
        XCTAssertEqual(second.slug, "scoreboard-2", "slugs stay unique even without repos")
        let third = try await data.createProject(name: "Old Club", chats: ["old-club"])
        XCTAssertEqual(third.slug, "old-club-2", "a chat from an earlier storage is never picked up by a new app")
    }

    func testCreationRefusedShowsGitHubsWordsThenHandMadeRepoWorks() async throws {
        let fake = FakeGitHub()
        fake.refuseCreate = true
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        do {
            _ = try await data.bootstrap()
            XCTFail("should be refused")
        } catch let e as GitHubAPI.RepoCreationError {
            XCTAssertEqual(e.reason, .notAllowed)
            XCTAssertEqual(e.status, 403)
            XCTAssertTrue(e.friendly.message.contains("HTTP 403: Resource not accessible by integration"))
            XCTAssertTrue(e.friendly.message.contains("Repository creation"))
        }
        // The owner makes rocket-data by hand: Rocket fills it in, and it's not a Welcome back.
        fake.repos.insert("rocket-data")
        let r = try await data.bootstrap()
        XCTAssertEqual(r, .created)
        let fresh = try await data.settings()
        XCTAssertNil(fresh.monthlyCapUsd)
    }

    func testBootstrapThenWelcomeBack() async throws {
        let fake = FakeGitHub()
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        let first = try await data.bootstrap()
        XCTAssertEqual(first, .created)
        let s = try await data.settings()
        XCTAssertNil(s.monthlyCapUsd, "cap has no default")
        try await data.updateSettings("cap") { $0.monthlyCapUsd = 50 }
        let second = try await data.bootstrap()
        XCTAssertEqual(second, .welcomeBack)
        let s2 = try await data.settings()
        XCTAssertEqual(s2.monthlyCapUsd, 50, "welcome back never resets the cap")
    }

    func testConflictReapplies() async throws {
        let fake = FakeGitHub()
        fake.repos.insert("rocket-data")
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        fake.conflictsLeft = 1
        let idx = try await data.updateProjects("add") { $0.projects.append(Project(slug: "mine", name: "Mine", repo: "rocket-p-mine")) }
        XCTAssertEqual(Set(idx.projects.map(\.slug)), ["other", "mine"], "the other writer's change is kept")
    }

    func testCreateProjectSuffix() async throws {
        // No new repo is ever made: a second "Todo" gets slug todo-2 on a rocket-data branch,
        // even when a rocket-p-todo repo already exists.
        let fake = FakeGitHub()
        fake.repos = ["rocket-data", "rocket-p-todo"]
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        _ = try await data.bootstrap()
        let first = try await data.createProject(name: "Todo")
        XCTAssertEqual(first.repo, "rocket-data")
        XCTAssertEqual(first.branch, "project/todo")
        let p = try await data.createProject(name: "Todo")
        XCTAssertEqual(p.repo, "rocket-data")
        XCTAssertEqual(p.branch, "project/todo-2")
        XCTAssertEqual(p.slug, "todo-2")
        XCTAssertFalse(fake.repos.contains("rocket-p-todo-2"), "no new repo is made")
    }
}

final class NetworkTests: XCTestCase {
    func testBuildComputerNetwork() {
        let n = BuildComputerNetwork()
        XCTAssertTrue(n.allowOut.contains("api.github.com"))
        XCTAssertFalse(n.allowOut.contains { $0.contains("*") }, "never a wildcard")
        let json = n.json
        XCTAssertEqual(json["allowPublicTraffic"] as? Bool, false)
        XCTAssertEqual(json["dnsServers"] as? [String], ["8.8.8.8"]) // must match resolv.conf
        let gh = (n.rules["github.com"]?.first?["transform"] as? [String: Any])?["headers"] as? [String: String]
        XCTAssertEqual(gh?["Authorization"], "Basic ${e2b.secrets.rocket_github_basic}")
        XCTAssertLessThan(SecretName.all.count, SecretName.warnAt)
    }
}

final class SettingsDecodingTests: XCTestCase {
    func testOldSettingsKeepTheCap() throws {
        let json = #"{"monthly_cap_usd": 42, "theme": "warm_paper"}"#.data(using: .utf8)!
        var s = try JSONCoding.decoder.decode(Settings.self, from: json)
        s.createdAt = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(s.monthlyCapUsd, 42)
        XCTAssertEqual(s.theme, .warmPaper)
        XCTAssertFalse(s.sourceLimitsConfirmed)
        let round = try JSONCoding.decoder.decode(Settings.self, from: JSONCoding.encoder.encode(s))
        XCTAssertEqual(round, s)
    }
}
