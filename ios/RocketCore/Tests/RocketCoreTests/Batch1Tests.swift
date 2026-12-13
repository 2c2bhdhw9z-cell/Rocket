import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

final class PutFileFake: HTTPTransport, @unchecked Sendable {
    var bodies: [[String: Any]] = []
    func send(_ r: URLRequest) async throws -> HTTPResponse {
        let body = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        if let body { bodies.append(body) }
        let obj: [String: Any] = ["content": ["sha": "abc"]]
        return HTTPResponse(status: 201, headers: [:], body: try JSONSerialization.data(withJSONObject: obj))
    }
}

final class Batch1Tests: XCTestCase {
    func testSaveCodeSendsTheBranchSoAProjectOnRocketDataIsUpdated() async throws {
        let fake = PutFileFake()
        let sha = try await GitHubAPI(token: "t", transport: fake).saveCode(owner: "me", repo: "rocket-data", path: "src/App.tsx",
                                                                           text: "export default 1\n", sha: "old", message: "rocket: save App.tsx",
                                                                           branch: "project/garden")
        XCTAssertEqual(sha, "abc")
        XCTAssertEqual(fake.bodies.first?["branch"] as? String, "project/garden")
        XCTAssertEqual(fake.bodies.first?["sha"] as? String, "old")
        XCTAssertEqual(fake.bodies.first?["message"] as? String, "rocket: save App.tsx")
    }

    func testEveryReadyMadeServerIsHttpsAndPublic() {
        XCTAssertGreaterThanOrEqual(MCPPreset.readyMade.count, 6)
        var seen = Set<String>()
        for p in MCPPreset.readyMade {
            XCTAssertEqual(URL(string: p.url)?.scheme, "https", p.url)
            XCTAssertFalse(p.name.isEmpty)
            XCTAssertFalse(p.about.isEmpty)
            XCTAssertTrue(seen.insert(p.url).inserted, "duplicate \(p.url)")
            XCTAssertNil(URLSafety.check(p.url), p.url)
        }
    }

    func testACheckpointDecodesFromTheHistoryPayload() throws {
        let data = Data(#"{"sha":"abc1234","at":"2026-12-07T17:00:00Z","subject":"Task 1: scores"}"#.utf8)
        let c = try JSONCoding.decoder.decode(Checkpoint.self, from: data)
        XCTAssertEqual(c.sha, "abc1234")
        XCTAssertEqual(c.subject, "Task 1: scores")
        XCTAssertEqual(c.id, "abc1234")
    }
}
