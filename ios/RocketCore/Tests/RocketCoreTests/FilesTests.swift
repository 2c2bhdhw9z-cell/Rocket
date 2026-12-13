import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

final class FakeContents: HTTPTransport, @unchecked Sendable {
    var seen: [String] = []
    let lock = NSLock()
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        seen.append(request.url!.absoluteString)
        let path = request.url!.path
        if path.hasSuffix("/contents/missing") { return HTTPResponse(status: 404, headers: [:], body: Data("{}".utf8)) }
        let items: [[String: Any]] = [
            ["name": "package.json", "path": "package.json", "type": "file", "size": 120],
            ["name": "src", "path": "src", "type": "dir"],
            ["name": "README.md", "path": "README.md", "type": "file", "size": 40],
            ["name": "assets", "path": "assets", "type": "dir"],
        ]
        return HTTPResponse(status: 200, headers: [:], body: try JSONSerialization.data(withJSONObject: items))
    }
}

final class FilesTests: XCTestCase {
    func testListDirectorySortsFoldersFirstAndPassesRef() async throws {
        let fake = FakeContents()
        let api = GitHubAPI(token: "t", transport: fake)
        let list = try await api.listDirectory(owner: "me", repo: "rocket-data", path: "/", ref: "project/scores")
        XCTAssertEqual(list.map(\.name), ["assets", "src", "package.json", "README.md"])
        XCTAssertTrue(list[0].isFolder)
        XCTAssertTrue(fake.seen[0].hasSuffix("/repos/me/rocket-data/contents?ref=project/scores"), fake.seen[0])
    }

    func testListDirectoryMissingIsEmpty() async throws {
        let api = GitHubAPI(token: "t", transport: FakeContents())
        let list = try await api.listDirectory(owner: "me", repo: "r", path: "missing")
        XCTAssertEqual(list, [])
    }
}

final class ModelNameTests: XCTestCase {
    func testPrettyNames() {
        XCTAssertEqual(ModelName.pretty("anthropic/claude-sonnet-4.5"), "Claude Sonnet 4.5")
        XCTAssertEqual(ModelName.pretty("claude-haiku-4-5-20251001"), "Claude Haiku 4.5")
        XCTAssertEqual(ModelName.pretty("openai/gpt-5-mini"), "GPT-5 Mini")
        XCTAssertEqual(ModelName.pretty("google/gemini-3-flash"), "Gemini 3 Flash")
        XCTAssertEqual(ModelName.maker("anthropic/claude-sonnet-4.5"), "Anthropic")
        XCTAssertEqual(ModelName.maker("deepseek/deepseek-v4"), "DeepSeek")
    }
}

import XCTest
@testable import RocketCore

final class ChatsFileTests: XCTestCase {
    func testDecodesWorkerChats() throws {
        let json = """
        {"chats":[{"id":"demo","project_slug":"demo","title":"First chat","branch":"main","created_at":"2026-11-30T10:00:00Z","continued_in":"abc"},
        {"id":"abc","project_slug":"demo","title":"First chat (part 2)","branch":"main","created_at":"2026-11-30T11:00:00Z","continued_from":"demo","summary":"Goals"},
        {"id":"f1","project_slug":"demo","title":"Fork 1 of First chat","branch":"rocket-fork-f1","created_at":"2026-11-30T12:00:00Z","forked_from":"demo","milestone_id":null}]}
        """
        let f = try JSONCoding.decoder.decode(ChatsFile.self, from: Data(json.utf8))
        XCTAssertEqual(f.chats.count, 3)
        XCTAssertEqual(f.chats[1].summary, "Goals")
        XCTAssertTrue(f.chats[2].isFork)
        XCTAssertEqual(ChatsFile().withFirst("demo").first?.id, "demo")
    }
}

final class KeepAliveTests: XCTestCase {
    func testWorkflowAndLevels() throws {
        let y = KeepAlive.workflow(ref: "abcd", publishableKey: "sb_publishable_x")
        XCTAssertTrue(y.contains("cron: \"17 */6 * * *\""))
        XCTAssertTrue(y.contains("https://abcd.supabase.co"))
        XCTAssertTrue(y.contains("\\n' \"$(date"))
        XCTAssertEqual(KeepAlive.level(databaseBytes: 100_000_000), .fine)
        XCTAssertEqual(KeepAlive.level(databaseBytes: 360_000_000), .warn)
        XCTAssertEqual(KeepAlive.level(databaseBytes: 460_000_000), .block)
        let st = try JSONCoding.decoder.decode(KeepAlive.Status.self, from: Data(#"{"at":"2026-11-30T10:00:00Z","ok":false,"failures_in_a_row":2}"#.utf8))
        XCTAssertTrue(st.needsAttention)
    }
}


final class IntegrationNetworkTests: XCTestCase {
    func testOnlyIntegrationsInUseReachTheNetwork() throws {
        var a = Integration(id: "lin", kind: .mcp, name: "Linear", url: "https://mcp.linear.app/mcp", projects: ["x"])
        a.hasKey = true
        let b = Integration(id: "wx", kind: .webapi, name: "Weather", baseUrl: "https://api.weather.gov/", projects: ["x"])
        let c = Integration(id: "off", kind: .webapi, name: "Off", baseUrl: "https://off.example.com/")
        let f = IntegrationsFile(items: [a, b, c])
        XCTAssertEqual(f.liveSecrets.map(\.host), ["mcp.linear.app"])
        XCTAssertEqual(f.liveOpenHosts, ["api.weather.gov"])
        let net = BuildComputerNetwork(integrationHosts: f.liveOpenHosts, integrationSecrets: f.liveSecrets)
        XCTAssertTrue(net.allowOut.contains("mcp.linear.app"))
        XCTAssertFalse(net.allowOut.contains("off.example.com"))
        XCTAssertNotNil(net.rules["mcp.linear.app"])
        let data = try JSONCoding.encoder.encode(f)
        let back = try JSONCoding.decoder.decode(IntegrationsFile.self, from: data)
        XCTAssertEqual(back, f)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("has_key"))
    }
}

final class KeyBalanceTests: XCTestCase {
    func testWarnsAWeekAheadAndWhenExpired() throws {
        let b = try XCTUnwrap(KeyBalance.parse(Data(#"{"object":"balance","balance_usd":54.77,"expires_at":"2027-01-29T19:00:00Z","is_active":true}"#.utf8)))
        XCTAssertEqual(b.balanceUsd, 54.77)
        let exp = try XCTUnwrap(b.expiresAt)
        XCTAssertNil(b.warning(now: exp.addingTimeInterval(-10 * 86_400)))
        XCTAssertTrue(b.warning(now: exp.addingTimeInterval(-3.5 * 86_400))?.contains("in 3 days") == true)
        XCTAssertTrue(b.warning(now: exp.addingTimeInterval(60))?.contains("has run out") == true)
        XCTAssertNil(KeyBalance.parse(Data(#"{"balance_usd":1,"expires_at":null,"is_active":true}"#.utf8))?.warning())
    }
}
