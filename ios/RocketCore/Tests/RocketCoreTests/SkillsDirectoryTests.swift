import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

final class FakeSkillsRepo: HTTPTransport, @unchecked Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let p = request.url!.path
        if p == "/repos/anthropics/skills" { return HTTPResponse(status: 200, headers: [:], body: Data(#"{"default_branch":"main"}"#.utf8)) }
        if p.hasPrefix("/repos/anthropics/skills/git/trees/main") {
            return HTTPResponse(status: 200, headers: [:], body: Data(#"{"tree":[{"path":"README.md","type":"blob"},{"path":"skills/pdf/SKILL.md","type":"blob"},{"path":"skills/pdf/forms.md","type":"blob"},{"path":"old/skills/pdf/SKILL.md","type":"blob"}]}"#.utf8))
        }
        return HTTPResponse(status: 404, headers: [:], body: Data("{}".utf8))
    }
}

final class SkillsDirectoryTests: XCTestCase {
    func testCanvasNextSpotSkipsTakenSpots() {
        var c = Canvas(items: [CanvasItem(kind: .note, title: "a", x: 40, y: 40), CanvasItem(kind: .note, title: "c", x: 560, y: 40)])
        XCTAssertTrue(c.nextSpot() == (300, 40))   // the gap a removed card left
        c.items.append(CanvasItem(kind: .note, title: "b", x: 300, y: 40))
        XCTAssertTrue(c.nextSpot() == (820, 40))
    }

    func testInstallsLabel() {
        XCTAssertEqual(SkillsDirectory.installsLabel(194_349), "194.3K installs")
        XCTAssertEqual(SkillsDirectory.installsLabel(2_000), "2K installs")
        XCTAssertEqual(SkillsDirectory.installsLabel(1_234_567), "1.2M installs")
        XCTAssertEqual(SkillsDirectory.installsLabel(999_960), "1M installs")
        XCTAssertEqual(SkillsDirectory.installsLabel(812), "812 installs")
        XCTAssertEqual(SkillsDirectory.installsLabel(1), "1 install")
    }

    func testParseDropsDuplicatesAndOddSources() {
        let body = Data(#"{"skills":[{"id":"anthropics/skills/pdf","source":"anthropics/skills","skillId":"pdf","name":"pdf","installs":240974},{"id":"x/y/pdf","source":"x/y","skillId":"pdf","name":"pdf","installs":3,"isDuplicate":true},{"id":"bad","source":"not a repo","skillId":"z","name":"z"}]}"#.utf8)
        let hits = SkillsDirectory.parse(body)
        XCTAssertEqual(hits.map(\.id), ["anthropics/skills/pdf"])
        XCTAssertEqual(hits[0].installs, 240974)
    }

    func testFolderPicksShortestNamedFolderOrRoot() {
        XCTAssertEqual(SkillsDirectory.folder(in: ["a/pdf/SKILL.md", "pdf/SKILL.md", "docx/SKILL.md"], skillId: "pdf", repoName: "skills"), "pdf")
        XCTAssertEqual(SkillsDirectory.folder(in: ["SKILL.md", "README.md"], skillId: "my-skill", repoName: "my-skill"), "")
        XCTAssertNil(SkillsDirectory.folder(in: ["docx/SKILL.md", "xlsx/SKILL.md"], skillId: "pdf", repoName: "skills"))
    }

    func testFolderLinkUsesDefaultBranch() async throws {
        let api = GitHubAPI(token: "t", transport: FakeSkillsRepo())
        let link = try await api.skillFolderLink(.init(id: "anthropics/skills/pdf", source: "anthropics/skills", skillId: "pdf", name: "pdf", installs: 1))
        XCTAssertEqual(link, "https://github.com/anthropics/skills/tree/main/skills/pdf")
    }
}

final class IntelligenceTests: XCTestCase {
    func testWorkflowRunsAtAnOddMinuteAndOnlyCommitsItsOwnPaths() {
        let y = Intelligence.workflow()
        XCTAssertTrue(y.contains(Intelligence.version))
        XCTAssertTrue(y.contains("cron: \"41 6 * * *\""))
        XCTAssertTrue(y.contains("git add intelligence/pages intelligence/changes.jsonl intelligence/status.json"))
        XCTAssertFalse(y.lowercased().contains("api_key"))
        XCTAssertTrue(y.contains("          const UA = 'rocket-watch/1"))
        XCTAssertTrue(y.contains("\n          ROCKET_EOF\n"))
    }

    func testSnapshotDecodes() throws {
        let json = #"{"links":[{"id":"a1","url":"https://www.example.com/p","slug":"club","added_at":"x"}],"status":{"a1":{"at":"t","ok":true,"changed":true}},"notes":[{"id":"n","link_id":"a1","url":"https://www.example.com/p","slug":"club","at":"t","change_at":"t","text":"Prices went up.","milestone_id":null}]}"#
        let s = try JSONDecoder().decode(Intelligence.Snapshot.self, from: Data(json.utf8))
        XCTAssertEqual(s.links[0].host, "example.com")
        XCTAssertEqual(s.notes[0].linkId, "a1")
        XCTAssertNil(s.notes[0].milestoneId)
    }
}
