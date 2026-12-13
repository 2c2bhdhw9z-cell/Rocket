import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class FakeE2B: HTTPTransport, @unchecked Sendable {
    var paths: [String] = []
    var recipe: [String: Any] = [:]
    var polls = 0
    var failBuild = false
    var blips = 0
    var templates: [[String: Any]] = []

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let path = request.url!.path + (request.url!.query.map { "?\($0)" } ?? "")
        paths.append("\(request.httpMethod ?? "GET") \(path)")
        func json(_ o: Any, _ s: Int = 200) -> HTTPResponse { HTTPResponse(status: s, headers: [:], body: try! JSONSerialization.data(withJSONObject: o)) }
        if path == "/templates" { return json(templates) }
        if path == "/v3/templates" { return json(["templateID": "tpl1", "buildID": "b1", "names": ["rocket-worker"], "aliases": [], "public": false, "tags": ["default"]], 202) }
        if path.hasPrefix("/v2/templates/tpl1/builds/b1") {
            recipe = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            return json([:], 202)
        }
        if path.hasPrefix("/templates/tpl1/builds/b1/status") {
            polls += 1
            if polls >= 2, blips > 0 { blips -= 1; return json(["message": "bad gateway"], 502) }
            if polls == 1 { return json(["status": "building", "logEntries": [["timestamp": "x", "level": "info", "message": "Step 1/4: apt-get"]]]) }
            if failBuild { return json(["status": "error", "logEntries": [["timestamp": "x", "level": "error", "message": "npm ERR! missing script: build"]], "reason": ["message": "step 4 failed"]]) }
            return json(["status": "ready", "logEntries": []])
        }
        return json(["message": "nope"], 404)
    }
}

final class TemplateTests: XCTestCase {
    func testRecipeIsPinnedAndNeedsNoUpload() {
        let r = E2BTemplates.worker(ref: "8792511709d899f455779ff5c37e1ddb619fbf44")
        XCTAssertEqual(r["fromImage"] as? String, "node:24")
        let steps = r["steps"] as! [[String: Any]]
        XCTAssertFalse(steps.contains { ($0["type"] as? String) == "COPY" }, "no file upload: the code comes from GitHub")
        let cmds = steps.compactMap { ($0["args"] as? [String])?.first }.joined(separator: "\n")
        XCTAssertTrue(cmds.contains("git fetch -q --depth 1 origin 8792511709d899f455779ff5c37e1ddb619fbf44"))
        XCTAssertTrue(cmds.contains("npm run build"))
        XCTAssertEqual(r["startCmd"] as? String, "node /opt/rocket/worker/dist/main.js")
        XCTAssertTrue(E2BTemplates.checkout("; rm -rf /").contains("origin rocket"), "odd refs fall back to the branch")
    }

    func testBuildsAndReportsLines() async throws {
        let fake = FakeE2B()
        let api = E2BAPI(apiKey: "k", transport: fake)
        let before = try await api.templateExists(name: "rocket-worker")
        XCTAssertFalse(before)
        let lines = LineBox()
        try await api.buildTemplate(name: "rocket-worker", cpuCount: 1, memoryMB: 1024, template: E2BTemplates.worker(ref: "abc"),
                                    poll: .milliseconds(1)) { await lines.add($0) }
        let seen = await lines.all
        XCTAssertEqual(seen, ["Step 1/4: apt-get"])
        XCTAssertEqual(fake.recipe["fromImage"] as? String, "node:24")
        fake.templates = [["templateID": "tpl1", "names": ["rocket-worker"], "buildStatus": "ready"]]
        let after = try await api.templateExists(name: "rocket-worker")
        XCTAssertTrue(after)
    }

    func testStatusBlipsDoNotFailTheBuild() async throws {
        let fake = FakeE2B()
        fake.blips = 3
        let api = E2BAPI(apiKey: "k", transport: fake)
        try await api.buildTemplate(name: "rocket-worker", cpuCount: 1, memoryMB: 1024, template: [:], poll: .milliseconds(1)) { _ in }
        XCTAssertEqual(fake.blips, 0)
    }

    func testBuildFailureShowsE2BsReason() async throws {
        let fake = FakeE2B()
        fake.failBuild = true
        let api = E2BAPI(apiKey: "k", transport: fake)
        do {
            try await api.buildTemplate(name: "rocket-worker", cpuCount: 1, memoryMB: 1024, template: [:], poll: .milliseconds(1)) { _ in }
            XCTFail("should fail")
        } catch let e as FriendlyError {
            XCTAssertTrue(e.message.contains("step 4 failed"))
            XCTAssertTrue(e.detail.contains("missing script"))
        }
    }
}

actor LineBox {
    var all: [String] = []
    func add(_ s: String) { all.append(s) }
}

final class FakeSecrets: HTTPTransport, @unchecked Sendable {
    var paths: [String] = []
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let q = request.url!.query ?? ""
        paths.append(q)
        let page = q.contains("nextToken=p2") ? 2 : 1
        let names = (0..<(page == 1 ? 100 : 3)).map { ["name": "s\(page)-\($0)"] }
        return HTTPResponse(status: 200, headers: page == 1 ? ["X-Next-Token": "p2"] : [:], body: try! JSONSerialization.data(withJSONObject: names))
    }
}

final class SecretPagingTests: XCTestCase {
    func testSecretNamesFollowsNextToken() async throws {
        let fake = FakeSecrets()
        let names = try await E2BAPI(apiKey: "k", transport: fake).secretNames()
        XCTAssertEqual(names.count, 103)
        XCTAssertEqual(fake.paths.count, 2)
    }
}

final class BuildComputerGitOnlyTests: XCTestCase {
    /// Rule 50: whatever the sign-in can do, the build computer only gets git, never the GitHub API.
    func testNoGitHubAPIKeyOnTheBuildComputer() {
        let r = BuildComputerNetwork().rules
        XCTAssertNil(r["api.github.com"])
        XCTAssertNil(r["uploads.github.com"])
        XCTAssertNotNil(r["github.com"])
        XCTAssertFalse("\(r)".contains(SecretName.githubBearer))
    }
}
