import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A scripted GitHub: each poll gets the next reply; a clock that only moves when the poller sleeps.
final class ScriptedGitHub: HTTPTransport, @unchecked Sendable {
    var replies: [Result<(Int, String), Error>]
    var polls = 0
    init(_ r: [Result<(Int, String), Error>]) { replies = r }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        polls += 1
        let r = replies.isEmpty ? .success((200, "{\"error\":\"authorization_pending\"}")) : replies.removeFirst()
        switch r {
        case .failure(let e): throw e
        case .success(let (s, b)): return HTTPResponse(status: s, headers: [:], body: Data(b.utf8))
        }
    }
}

final class Clock: @unchecked Sendable {
    var t = Date(timeIntervalSince1970: 1_000_000)
    func now() -> Date { t }
    func sleep(_ s: TimeInterval) { t = t.addingTimeInterval(s) }
}

final class DeviceSignInTests: XCTestCase {
    let code = DeviceCode(deviceCode: "dc", userCode: "AAAA-BBBB", verificationUri: "https://github.com/login/device", expiresIn: 900, interval: 5)
    let pending = Result<(Int, String), Error>.success((200, "{\"error\":\"authorization_pending\"}"))
    let tokenReply = Result<(Int, String), Error>.success((200, "{\"access_token\":\"gho_x\",\"expires_in\":28800,\"refresh_token\":\"ghr_y\",\"refresh_token_expires_in\":15897600,\"token_type\":\"bearer\",\"scope\":\"\"}"))

    private func session(_ replies: [Result<(Int, String), Error>], _ clock: Clock, code: DeviceCode? = nil) -> (DeviceSignIn, ScriptedGitHub) {
        let gh = ScriptedGitHub(replies)
        let flow = GitHubDeviceFlow(clientId: "Iv1", transport: gh)
        return (DeviceSignIn(flow: flow, code: code ?? self.code, now: { clock.now() }, sleep: { clock.sleep($0) }), gh)
    }

    func testPendingThenTokenFinishes() async {
        let c = Clock()
        let (s, gh) = session([pending, pending, tokenReply], c)
        let out = await s.run()
        guard case .token(let t) = out else { return XCTFail("\(out)") }
        XCTAssertEqual(t.accessToken, "gho_x"); XCTAssertEqual(t.kind, "app"); XCTAssertNotNil(t.refreshToken)
        XCTAssertEqual(gh.polls, 3)
    }

    func testSlowDownAddsFiveSecondsAndKeepsGoing() async {
        let c = Clock()
        let (s, gh) = session([.success((200, "{\"error\":\"slow_down\",\"interval\":10}")), tokenReply], c)
        let start = c.now()
        let out = await s.run()
        guard case .token = out else { return XCTFail("\(out)") }
        XCTAssertEqual(gh.polls, 2)
        XCTAssertGreaterThanOrEqual(c.now().timeIntervalSince(start), 15, "5s first, then the slowed 10s")
    }

    func testMissedChecksAreRetriedAndSaidAloud() async {
        let c = Clock()
        let down = Result<(Int, String), Error>.failure(FriendlyError("Couldn't reach the internet."))
        let (s, _) = session([down, down, down, .success((502, "<html>bad gateway</html>")), tokenReply], c)
        let lines = LineBag()
        let out = await s.run(progress: { lines.add($0.line) })
        guard case .token = out else { return XCTFail("\(out)") }
        XCTAssertTrue(lines.all.contains { $0.contains("Can't reach GitHub") })
    }

    func testRealErrorsEndWithAPlainReason() async {
        for (err, word) in [("device_flow_disabled", "Enable Device Flow"), ("incorrect_client_credentials", "Client ID"), ("incorrect_device_code", "no longer valid")] {
            let c = Clock()
            let (s, _) = session([.success((200, "{\"error\":\"\(err)\"}"))], c)
            guard case .failed(let why) = await s.run() else { return XCTFail(err) }
            XCTAssertTrue(why.contains(word), why)
        }
        let (d, _) = session([.success((200, "{\"error\":\"access_denied\"}"))], Clock())
        let denied = await d.run()
        XCTAssertEqual(denied, .denied)
        let (e, _) = session([.success((200, "{\"error\":\"expired_token\"}"))], Clock())
        let expired = await e.run()
        XCTAssertEqual(expired, .expired)
    }

    func testEndsWhenTheCodeRunsOutEvenIfNothingAnswers() async {
        let c = Clock()
        let (s, _) = session([], c, code: DeviceCode(deviceCode: "dc", userCode: "A", verificationUri: "x", expiresIn: 60, interval: 5))
        let out = await s.run()
        XCTAssertEqual(out, .expired)
    }

    func testNudgePollsAtOnceAndStopEndsIt() async {
        let c = Clock()
        let (s, gh) = session([tokenReply], c)
        s.nudge()
        let start = c.now()
        let out = await s.run()
        guard case .token = out else { return XCTFail("\(out)") }
        XCTAssertEqual(gh.polls, 1)
        XCTAssertEqual(c.now(), start, "no waiting after a nudge")
        let (s2, _) = session([], Clock())
        s2.stop()
        let stopped = await s2.run()
        XCTAssertEqual(stopped, .cancelled)
    }
}

final class LineBag: @unchecked Sendable {
    private let l = NSLock(); private var a: [String] = []
    func add(_ s: String) { l.lock(); a.append(s); l.unlock() }
    var all: [String] { l.lock(); defer { l.unlock() }; return a }
}
