import XCTest
import RocketCore  // deliberately not @testable: proves the app can use these from outside the package

final class PublicAPITests: XCTestCase {
    func testAppFacingInitializers() {
        _ = GitHubUser(login: "me", id: 1, name: "Me", avatarUrl: nil)
        _ = GitHubToken(accessToken: "x", kind: "app")
        _ = Project(slug: "a", name: "A", repo: "rocket-p-a", pinned: true, updatedAt: Date(), mode: .quick)
        _ = Milestone(position: 0, title: "t", description: "d", glyphWords: "g", iconName: "trophy", status: .done,
                      doneBy: .system, threadId: "t", mockupBrief: "b", commitShas: ["x"])
        _ = ChatMessage(threadId: "t", parentId: nil, role: .owner, provenance: .owner, text: "hi")
        _ = Roadmap(milestones: [])
        _ = ProjectsIndex(projects: [])
        var s = Settings()
        s.monthlyCapUsd = 1
        _ = FriendlyError("x", action: "y")
        _ = RGB(r: 1, g: 0, b: 0).mixed(with: .white, amount: 0.5)
        _ = ModelCatalog(baseURL: "https://x", key: "k")
        _ = E2BAPI(apiKey: "k")
        _ = GitHubDeviceFlow(clientId: "c")
        _ = RocketDataRepo(api: GitHubAPI(token: "t"), owner: "me")
        XCTAssertTrue(true)
    }
}

final class ClientIDTests: XCTestCase {
    func testClientIdValidation() {
        XCTAssertEqual(try? GitHubClientID.validate("  Iv23liAbC123 \n").get(), "Iv23liAbC123")
        if case .failure(let e) = GitHubClientID.validate("SHA256:abc+def=") { XCTAssertEqual(e.message, GitHubClientID.fingerprintMessage) } else { XCTFail() }
        if case .success = GitHubClientID.validate("Ov23abc") { XCTFail() }
        if case .success = GitHubClientID.validate("") { XCTFail() }
    }
}

final class StepFourToNineTests: XCTestCase {
    func testWorkerJSONDecodes() throws {
        let line = #"{"id":"a1","thread_id":"demo","parent_id":null,"role":"assistant","provenance":"agent","text":"Done.","commit_sha":"abc","created_at":"2026-11-29T20:00:00Z"}"#
        let msgs = ChatLines.parse(Data((line + "\nnot json\n").utf8), threadId: "demo")
        XCTAssertEqual(msgs.count, 1)
        XCTAssertEqual(msgs[0].commitSha, "abc")
        let rm = #"{"milestones":[{"id":"m1","position":0,"title":"A","description":"B","status":"in_progress","commit_shas":["x"]}]}"#
        let r = try JSONCoding.decoder.decode(Roadmap.self, from: Data(rm.utf8))
        XCTAssertEqual(r.milestones[0].status, .inProgress)
        XCTAssertEqual(r.milestones[0].iconName, "circle.dashed")
    }

    func testCanvasVersionsAndSearch() {
        var c = Canvas()
        let a = c.addFile(title: "spec.pdf", assetRef: "1", size: 10)
        XCTAssertEqual(a.kind, .pdf)
        let b = c.addFile(title: "spec.pdf", assetRef: "2", size: 12)
        XCTAssertEqual(c.items.count, 1)
        XCTAssertEqual(b.versions, ["1"])
        XCTAssertEqual(c.search("spec").count, 1)
        XCTAssertEqual(CanvasKind.forFile("x.IPA"), .ipa)
    }

    func testIntegrationSecretsOnlyForEnabledProjects() {
        let f = IntegrationsFile(items: [Integration(id: "w1", kind: .webapi, name: "W", baseUrl: "https://api.example.com/v1", projects: ["demo"])])
        XCTAssertEqual(f.secrets(for: "demo").map(\.host), ["api.example.com"])
        XCTAssertTrue(f.secrets(for: "other").isEmpty)
        let n = BuildComputerNetwork(integrationSecrets: f.secrets(for: "demo"), previewHosts: ["8081-abc.e2b.app", "*.e2b.app"])
        XCTAssertTrue(n.allowOut.contains("api.example.com"))
        XCTAssertTrue(n.allowOut.contains("8081-abc.e2b.app"))
        XCTAssertFalse(n.allowOut.contains("*.e2b.app"))
        let h = (n.rules["api.example.com"]?.first?["transform"] as? [String: Any])?["headers"] as? [String: String]
        XCTAssertEqual(h?["Authorization"], "Bearer ${e2b.secrets.rocket_int_w1}")
        XCTAssertNotNil(IntegrationCheck.check(url: "http://x.com"))
        XCTAssertNotNil(IntegrationCheck.check(url: "https://192.168.1.2/mcp"))
        XCTAssertNil(IntegrationCheck.check(url: "https://mcp.example.com/mcp"))
    }

    func testAppDataSQL() {
        XCTAssertEqual(AppDataSQL.appId(for: "club-scores"), "club_scores")
        XCTAssertEqual(AppDataSQL.schema("club_scores"), "app_club_scores_test")
        XCTAssertTrue(AppDataSQL.setup(appId: "x").contains("create schema if not exists app_x_test"))
        XCTAssertTrue(AppDataSQL.isDestructive("DROP TABLE a;"))
        XCTAssertFalse(AppDataSQL.isDestructive("delete from a where id = 1;"))
        let l = AppDataSQL.layout(["create table app_x_test.matches (id uuid primary key, home text, away text);"])
        XCTAssertEqual(l.first?.table, "matches")
        XCTAssertEqual(l.first?.columns, ["id", "home", "away"])
    }
}

