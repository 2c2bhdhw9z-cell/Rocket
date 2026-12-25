import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// GitHub as the sign-in sees it: one access token works at a time, a refresh token works once.
final class TokenGitHub: HTTPTransport, @unchecked Sendable {
    var valid: Set<String> = []
    var refreshable: Set<String> = []
    var renewals = 0
    var sent: [String] = []
    /// The next renewal fails this way instead.
    var renewalError: Error?
    let lock = NSLock()

    func send(_ r: URLRequest) async throws -> HTTPResponse {
        // Long enough for calls made together to overlap.
        try await Task.sleep(for: .milliseconds(5))
        return try answer(r)
    }

    private func answer(_ r: URLRequest) throws -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        func reply(_ status: Int, _ body: String) -> HTTPResponse { HTTPResponse(status: status, headers: [:], body: Data(body.utf8)) }
        if r.url!.path == "/login/oauth/access_token" {
            if let e = renewalError { renewalError = nil; throw e }
            let form = String(decoding: r.httpBody ?? Data(), as: UTF8.self)
            guard let old = refreshable.first(where: { form.contains("refresh_token=\($0)") }) else { return reply(200, #"{"error":"bad_refresh_token"}"#) }
            renewals += 1
            refreshable = ["r\(renewals)"]; valid = ["ghu_\(renewals)"]
            _ = old
            return reply(200, #"{"access_token":"ghu_\#(renewals)","expires_in":28800,"refresh_token":"r\#(renewals)","refresh_token_expires_in":15897600}"#)
        }
        let t = (r.value(forHTTPHeaderField: "Authorization") ?? "").replacingOccurrences(of: "Bearer ", with: "")
        sent.append(t)
        return valid.contains(t) ? reply(200, #"{"login":"brett","id":7}"#) : reply(401, #"{"message":"Bad credentials"}"#)
    }
}

final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [GitHubSession.Change] = []
    func add(_ c: GitHubSession.Change) { lock.lock(); list.append(c); lock.unlock() }
    var all: [GitHubSession.Change] { lock.lock(); defer { lock.unlock() }; return list }
    var renewed: [String] { all.compactMap { if case .renewed(let t) = $0 { return t.accessToken }; return nil } }
}

final class GitHubSessionTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func make(_ gh: TokenGitHub, hoursLeft: Double, refresh: String? = "r0", clock: Clock = Clock()) -> (GitHubAPI, Heard) {
        clock.t = start
        gh.valid = hoursLeft > 0 ? ["ghu_0"] : []
        gh.refreshable = ["r0"]
        let heard = Heard()
        let token = GitHubToken(accessToken: "ghu_0", expiresAt: start.addingTimeInterval(hoursLeft * 3600), refreshToken: refresh, kind: "app")
        let session = GitHubSession(token: token, now: { clock.now() },
                                    renew: { try await GitHubDeviceFlow(clientId: "Iv1", transport: gh).refresh($0, now: clock.now()) },
                                    changed: { heard.add($0) })
        return (GitHubAPI(token: "ghu_0", transport: gh, session: session), heard)
    }

    /// The bug: Rocket was left open overnight, and the 8-hour sign-in ran out with nothing to renew it.
    func testOpenOvernightRenewsBeforeTheNextCall() async throws {
        let gh = TokenGitHub(), clock = Clock()
        let (api, heard) = make(gh, hoursLeft: 8, clock: clock)
        _ = try await api.user()
        XCTAssertEqual(gh.renewals, 0, "nothing to renew yet")
        clock.sleep(9 * 3600)
        gh.valid = []
        let me = try await api.user()
        XCTAssertEqual(me.login, "brett")
        XCTAssertEqual(gh.sent, ["ghu_0", "ghu_1"], "the dead sign-in isn't even sent")
        XCTAssertEqual(heard.all.count, 1)
        XCTAssertEqual(heard.renewed, ["ghu_1"], "the app hears about it, to keep it")
    }

    /// A screen that loads several things at once must not use the refresh token twice: the second try would end the sign-in.
    func testManyCallsAtOnceRenewOnce() async throws {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 0)
        try await withThrowingTaskGroup(of: String.self) { g in
            for _ in 0..<12 { g.addTask { try await api.user().login } }
            for try await login in g { XCTAssertEqual(login, "brett") }
        }
        XCTAssertEqual(gh.renewals, 1)
        XCTAssertEqual(heard.renewed, ["ghu_1"])
    }

    /// GitHub dropped the sign-in early, though by the clock it should still work.
    func testRefusedEarlyRenewsAndGoesOnceMore() async throws {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 7)
        gh.valid = []
        _ = try await api.user()
        XCTAssertEqual(gh.sent, ["ghu_0", "ghu_1"])
        XCTAssertFalse(heard.all.contains(.ended))
    }

    func testReallyOverIsSaidOnceAndAsksToSignIn() async {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 0)
        gh.refreshable = []
        for _ in 0..<3 {
            do { _ = try await api.user(); XCTFail("should be refused") } catch {
                XCTAssertTrue(SignInFinish.isSignInInvalid(error))
            }
        }
        XCTAssertEqual(heard.all, [.ended])
    }

    func testAPastedTokenThatStopsWorkingIsOver() async {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 7, refresh: nil)
        gh.valid = []
        do { _ = try await api.user(); XCTFail("should be refused") } catch { XCTAssertTrue(SignInFinish.isSignInInvalid(error)) }
        XCTAssertEqual(heard.all, [.ended])
        XCTAssertEqual(gh.renewals, 0)
    }

    /// No network while renewing says nothing about the sign-in: it must not read as signed out.
    func testNoNetworkWhileRenewingIsNotTheEnd() async throws {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 0)
        gh.renewalError = FriendlyError("Couldn't reach the internet. Check your connection.")
        do { _ = try await api.user(); XCTFail("should fail") } catch { XCTAssertFalse(SignInFinish.isSignInInvalid(error)) }
        XCTAssertEqual(heard.all, [])
        _ = try await api.user()
        XCTAssertEqual(heard.renewed, ["ghu_1"], "back online, it renews")
    }

    func testABlipWithTimeLeftKeepsUsingTheSignIn() async throws {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 0.5)
        gh.renewalError = FriendlyError("Couldn't reach the internet. Check your connection.")
        _ = try await api.user()
        XCTAssertEqual(gh.sent, ["ghu_0"])
        XCTAssertEqual(heard.all, [])
    }

    /// GitHub refusing by mistake for a moment must not leave "sign in again" on screen for good.
    func testWorksAgainAfterAWrongRefusal() async throws {
        let gh = TokenGitHub()
        let (api, heard) = make(gh, hoursLeft: 7, refresh: nil)
        gh.valid = []
        _ = try? await api.user()
        gh.valid = ["ghu_0"]
        _ = try await api.user()
        XCTAssertEqual(heard.all, [.ended, .working])
    }

    func testFilesUseTheRenewedSignInToo() async throws {
        let gh = TokenGitHub()
        let (api, _) = make(gh, hoursLeft: 0)
        _ = try await api.downloadAsset(owner: "me", repo: "rocket-data", id: "1")
        XCTAssertEqual(gh.sent, ["ghu_1"])
    }
}

/// rocket-data that isn't where it belongs is said, never replaced by an empty one.
final class StorageMissingTests: XCTestCase {
    private func data(_ gh: FakeGitHub) -> RocketDataRepo { RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me") }

    func testNeverMakesANewOneWhenThisPhoneHadOne() async throws {
        let gh = FakeGitHub()
        do { _ = try await data(gh).bootstrap(hadOne: true); XCTFail("should stop") } catch let e as RocketDataRepo.NotFound {
            XCTAssertNil(e.movedTo)
            XCTAssertTrue(e.friendly.message.contains("“me”"))
        }
        XCTAssertFalse(gh.repos.contains("rocket-data"))
        XCTAssertTrue(gh.files.isEmpty)
    }

    /// The storage was moved to an organization; a phone that just signed in doesn't know there was one.
    func testSaysWhereItMovedEvenOnANewPhone() async throws {
        let gh = FakeGitHub()
        gh.elsewhere = ["club/rocket-data", "club/site"]
        do { _ = try await data(gh).bootstrap(); XCTFail("should stop") } catch let e as RocketDataRepo.NotFound {
            XCTAssertEqual(e.movedTo, "club")
            XCTAssertTrue(e.friendly.message.contains("“club”"))
        }
        XCTAssertFalse(gh.repos.contains("rocket-data"))
    }

    func testTheOwnerCanChooseANewOne() async throws {
        let gh = FakeGitHub()
        gh.elsewhere = ["club/rocket-data"]
        let r = try await data(gh).bootstrap(hadOne: true, startOver: true)
        XCTAssertEqual(r, .created)
        XCTAssertTrue(gh.repos.contains("rocket-data"))
    }

    func testAMissingStorageIsItsOwnOutcome() async {
        let me = GitHubUser(login: "me", id: 7)
        let out = await SignInFinish.run(cachedUser: me, fetchUser: { me }, load: { _ in throw RocketDataRepo.NotFound(owner: "me") })
        guard case .storageMissing(let n, let u) = out else { return XCTFail("got \(out)") }
        XCTAssertEqual(n.owner, "me"); XCTAssertEqual(u, me)
    }
}
