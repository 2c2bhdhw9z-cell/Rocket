import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

final class FakeGitData: HTTPTransport, @unchecked Sendable {
    var calls: [(String, String, Any?)] = []
    var conflictOnce = false
    let lock = NSLock()
    func send(_ r: URLRequest) async throws -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        let p = r.url!.path, m = r.httpMethod ?? "GET"
        let body = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) }
        calls.append((m, p, body))
        func ok(_ o: Any, _ s: Int = 200) -> HTTPResponse { HTTPResponse(status: s, headers: [:], body: try! JSONSerialization.data(withJSONObject: o)) }
        switch (m, p) {
        case ("GET", "/repos/me/rocket-data"): return ok(["default_branch": "main"])
        case ("GET", "/repos/me/rocket-data/git/ref/heads/main"): return ok(["object": ["sha": "c1"]])
        case ("GET", "/repos/me/rocket-data/git/commits/c1"): return ok(["tree": ["sha": "t1"]])
        case ("GET", "/repos/me/rocket-data/git/trees/t1"):
            return ok(["tree": [["path": "projects/g/roadmap.json", "type": "blob"], ["path": "projects/g", "type": "tree"],
                                ["path": "projects/go/roadmap.json", "type": "blob"], ["path": "threads/g/0.jsonl", "type": "blob"],
                                ["path": "threads/g-2/0.jsonl", "type": "blob"], ["path": "settings.json", "type": "blob"]]])
        case ("POST", "/repos/me/rocket-data/git/trees"): return ok(["sha": "t2"], 201)
        case ("POST", "/repos/me/rocket-data/git/commits"): return ok(["sha": "c2"], 201)
        case ("PATCH", "/repos/me/rocket-data/git/refs/heads/main"):
            if conflictOnce { conflictOnce = false; return ok(["message": "Update is not a fast forward"], 422) }
            return ok(["object": ["sha": "c2"]])
        default: return ok(["message": "nope"], 404)
        }
    }
}

final class DataDeleteTests: XCTestCase {
    func testDeletesOnlyFilesUnderTheFoldersInOneCommit() async throws {
        let fake = FakeGitData()
        let n = try await GitHubAPI(token: "t", transport: fake).deleteFolders(owner: "me", repo: "rocket-data", folders: ["projects/g", "threads/g"], message: "rocket: delete project g")
        XCTAssertEqual(n, 2)
        let tree = fake.calls.first { $0.0 == "POST" && $0.1.hasSuffix("/git/trees") }?.2 as? [String: Any]
        let paths = (tree?["tree"] as? [[String: Any]])?.compactMap { $0["path"] as? String }
        XCTAssertEqual(paths, ["projects/g/roadmap.json", "threads/g/0.jsonl"])  // not projects/go or threads/g-2
        XCTAssertTrue((tree?["tree"] as? [[String: Any]])?.allSatisfy { $0["sha"] is NSNull } == true)
        XCTAssertEqual(tree?["base_tree"] as? String, "t1")
    }

    func testStartsAgainWhenSomeoneSavedInBetween() async throws {
        let fake = FakeGitData(); fake.conflictOnce = true
        let n = try await GitHubAPI(token: "t", transport: fake).deleteFolders(owner: "me", repo: "rocket-data", folders: ["threads/g"], message: "x")
        XCTAssertEqual(n, 1)
        XCTAssertEqual(fake.calls.filter { $0.0 == "PATCH" }.count, 2)
    }

    func testNothingToRemoveMakesNoCommit() async throws {
        let fake = FakeGitData()
        let n = try await GitHubAPI(token: "t", transport: fake).deleteFolders(owner: "me", repo: "rocket-data", folders: ["projects/none", "../x"], message: "x")
        XCTAssertEqual(n, 0)
        XCTAssertFalse(fake.calls.contains { $0.0 == "POST" })
    }
}
