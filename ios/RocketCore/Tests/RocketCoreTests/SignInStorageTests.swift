import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A Keychain that can be told to fail like a re-signed sideloaded install does.
final class FakeKeychain: KeychainBackend, @unchecked Sendable {
    var items: [String: String] = [:]
    var writeStatus: Int32 = 0
    /// Deletes silently do nothing (a copy the install can't touch).
    var deleteIgnored = false
    /// Writes "succeed" but nothing reads back (the item went to a group this copy can't see).
    var readsEmpty = false
    func read(account: String) -> (value: String?, status: Int32) {
        if readsEmpty { return (nil, -25300) }
        return (items[account], items[account] == nil ? -25300 : 0)
    }
    func write(_ value: String, account: String) -> Int32 {
        if writeStatus == 0 { items[account] = value }
        return writeStatus
    }
    func delete(account: String) { if !deleteIgnored { items[account] = nil } }
}

final class SignInStorageTests: XCTestCase {
    var dir: URL!
    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("secrets-\(UUID().uuidString)")
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testSavesToBothAndReadsBack() throws {
        let kc = FakeKeychain()
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        XCTAssertEqual(try store.save("tok", account: "github.token"), .both)
        XCTAssertEqual(store.read(account: "github.token"), "tok")
        XCTAssertEqual(SecretEnvelope.unwrap(SecretFiles(directory: dir).read(account: "github.token") ?? "").value, "tok")
    }

    func testKeychainMissingEntitlementFallsBackToFile() throws {
        let kc = FakeKeychain(); kc.writeStatus = -34018
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        XCTAssertEqual(try store.save("tok", account: "github.token"), .fileOnly)
        XCTAssertEqual(store.read(account: "github.token"), "tok")
    }

    func testWriteThatDoesNotReadBackCountsAsFailed() throws {
        let kc = FakeKeychain(); kc.readsEmpty = true
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        XCTAssertEqual(try store.save("tok", account: "github.token"), .fileOnly)
        XCTAssertEqual(store.read(account: "github.token"), "tok")
    }

    /// A new ipa, re-signed with another team: the old Keychain item is invisible, the container file is not.
    func testSurvivesAReSignedInstall() throws {
        try SecretStore(keychain: FakeKeychain(), files: SecretFiles(directory: dir)).save("tok", account: "github.token")
        let fresh = FakeKeychain()
        let store = SecretStore(keychain: fresh, files: SecretFiles(directory: dir))
        XCTAssertEqual(store.read(account: "github.token"), "tok")
        XCTAssertEqual(SecretEnvelope.unwrap(fresh.items["github.token"] ?? "").value, "tok", "put back into the new Keychain")
    }

    func testOlderKeychainOnlyItemGetsAFileCopyOnRead() {
        let kc = FakeKeychain(); kc.items["github.token"] = "old"
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        XCTAssertEqual(store.read(account: "github.token"), "old")
        XCTAssertEqual(SecretEnvelope.unwrap(SecretFiles(directory: dir).read(account: "github.token") ?? "").value, "old")
    }

    func testNowhereToSaveIsAPlainError() throws {
        let kc = FakeKeychain(); kc.writeStatus = -34018
        // A file where the directory should be: the backup can't be written.
        try Data("x".utf8).write(to: dir)
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        XCTAssertThrowsError(try store.save("tok", account: "github.token")) { e in
            let f = e as? FriendlyError
            XCTAssertEqual(f?.message, "Rocket couldn't save your sign-in on this iPhone.")
            XCTAssertTrue(f?.detail.contains("-34018") ?? false)
        }
    }

    func testRemoveClearsBoth() throws {
        let kc = FakeKeychain()
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        try store.save("tok", account: "a")
        try store.save(nil, account: "a")
        XCTAssertNil(store.read(account: "a"))
        XCTAssertNil(kc.items["a"])
    }

    // MARK: Token exchange OK -> never back to Welcome

    let userJSON = #"{"login":"brett","id":7}"#

    /// The bug in builds 72 and 73: right after the token arrived, the account wasn't known yet, so
    /// setup gave up and showed Welcome. Now the account is read from the token first.
    func testFreshSignInWithNoKnownAccountGoesIn() async {
        let gh = ScriptedGitHub([.success((200, userJSON))])
        let api = GitHubAPI(token: "t", transport: gh)
        var loadedFor: String?
        let out = await SignInFinish.run(cachedUser: nil, fetchUser: { try await api.user() },
                                         load: { u in loadedFor = RocketDataRepo(api: api, owner: u.login).owner })
        guard case .ready(let u) = out else { return XCTFail("expected ready, got \(out)") }
        XCTAssertEqual(u.login, "brett")
        XCTAssertEqual(loadedFor, "brett")
    }

    func testNoNetworkAfterTokenShowsAProblemNotWelcome() async {
        let api = GitHubAPI(token: "t", transport: ScriptedGitHub([.failure(URLError(.notConnectedToInternet))]))
        let out = await SignInFinish.run(cachedUser: nil, fetchUser: { try await api.user() }, load: { _ in })
        guard case .problem(let f) = out else { return XCTFail("expected problem, got \(out)") }
        XCTAssertTrue(f.message.contains("can't reach GitHub"))
    }

    func testGitHubDownAfterTokenShowsAProblem() async {
        let api = GitHubAPI(token: "t", transport: ScriptedGitHub([.success((502, "bad gateway"))]))
        let out = await SignInFinish.run(cachedUser: nil, fetchUser: { try await api.user() }, load: { _ in })
        guard case .problem = out else { return XCTFail("expected problem, got \(out)") }
    }

    func testOfflineLaunchWithKnownAccountGoesIn() async {
        let me = GitHubUser(login: "brett", id: 7)
        let out = await SignInFinish.run(cachedUser: me, fetchUser: { throw URLError(.timedOut) }, load: { _ in })
        guard case .inWithProblem(let u, _) = out else { return XCTFail("expected in, got \(out)") }
        XCTAssertEqual(u, me)
    }

    func testLoadFailureStillGoesIn() async {
        let out = await SignInFinish.run(cachedUser: nil, fetchUser: { GitHubUser(login: "brett", id: 7) },
                                         load: { _ in throw FriendlyError("Couldn't read settings.") })
        guard case .inWithProblem(let u, let f) = out else { return XCTFail("expected in, got \(out)") }
        XCTAssertEqual(u.login, "brett"); XCTAssertEqual(f.message, "Couldn't read settings.")
    }

    func testOnlyARealRejectionAsksToSignInAgain() async {
        let api = GitHubAPI(token: "t", transport: ScriptedGitHub([.success((401, #"{"message":"Bad credentials"}"#))]))
        let out = await SignInFinish.run(cachedUser: GitHubUser(login: "brett", id: 7), fetchUser: { try await api.user() }, load: { _ in })
        guard case .signInAgain(let f) = out else { return XCTFail("expected signInAgain, got \(out)") }
        XCTAssertFalse(f.message.isEmpty)
    }

    func testRefreshThatFailsForAnotherReasonKeepsTheSignIn() async {
        let flow = GitHubDeviceFlow(clientId: "Iv1", transport: ScriptedGitHub([.success((503, "unavailable"))]))
        let t = GitHubToken(accessToken: "a", expiresAt: Date(), refreshToken: "r", kind: "app")
        do { _ = try await flow.refresh(t); XCTFail("should throw") } catch {
            XCTAssertFalse(SignInFinish.isSignInInvalid(error))
        }
        let flow2 = GitHubDeviceFlow(clientId: "Iv1", transport: ScriptedGitHub([.success((200, #"{"error":"bad_refresh_token"}"#))]))
        do { _ = try await flow2.refresh(t); XCTFail("should throw") } catch {
            XCTAssertTrue(SignInFinish.isSignInInvalid(error))
        }
    }
}

/// Stores a raw value the way an older version did (no date).
final class TokenKindStorageTests: XCTestCase {
    var dir: URL!
    override func setUp() { dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinds-\(UUID().uuidString)") }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func encode(_ t: GitHubToken) -> String { String(decoding: try! JSONCoding.encoder.encode(t), as: UTF8.self) }
    func decode(_ s: String?) -> GitHubToken? { s.flatMap { try? JSONCoding.decoder.decode(GitHubToken.self, from: Data($0.utf8)) } }

    func testKindRoundTripsThroughKeychain() throws {
        let store = SecretStore(keychain: FakeKeychain(), files: SecretFiles(directory: dir))
        for kind in ["app", "pat"] {
            try store.save(encode(GitHubToken(accessToken: "x", kind: kind)), account: "github.token")
            XCTAssertEqual(decode(store.read(account: "github.token"))?.kind, kind)
        }
    }

    func testKindRoundTripsThroughTheFileWhenKeychainRefuses() throws {
        let kc = FakeKeychain(); kc.writeStatus = -34018
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir))
        try store.save(encode(GitHubToken(accessToken: "ghu_new", refreshToken: "ghr_r", kind: "app")), account: "github.token")
        let fresh = SecretStore(keychain: FakeKeychain(), files: SecretFiles(directory: dir))
        let t = decode(fresh.read(account: "github.token"))
        XCTAssertEqual(t?.kind, "app"); XCTAssertEqual(t?.refreshToken, "ghr_r")
    }

    /// The bug: the Keychain kept an old pasted-token sign-in it couldn't replace; the file had the new
    /// GitHub App sign-in. The old one used to win and Settings said "Pasted token".
    func testNewerFileCopyBeatsAnOldKeychainCopy() throws {
        let clock = Clock2()
        let kc = FakeKeychain()
        kc.items["github.token"] = encode(GitHubToken(accessToken: "ghp_old", kind: "pat"))   // bare, older copy
        kc.writeStatus = -34018
        kc.deleteIgnored = true
        let store = SecretStore(keychain: kc, files: SecretFiles(directory: dir), now: { clock.t })
        try store.save(encode(GitHubToken(accessToken: "ghu_new", kind: "app")), account: "github.token")
        // Next launch, the Keychain is readable again and still holds the old copy.
        kc.writeStatus = 0
        let t = decode(store.read(account: "github.token"))
        XCTAssertEqual(t?.accessToken, "ghu_new")
        XCTAssertEqual(t?.resolvedKind, "app")
    }

    func testKindFromGitHubPrefix() {
        XCTAssertEqual(GitHubToken.kindFromPrefix("ghu_abc"), "app")
        XCTAssertEqual(GitHubToken.kindFromPrefix("ghp_abc"), "pat")
        XCTAssertEqual(GitHubToken.kindFromPrefix("github_pat_abc"), "pat")
        XCTAssertNil(GitHubToken.kindFromPrefix("gho_abc"))
        XCTAssertTrue(GitHubToken(accessToken: "ghu_abc", kind: "pat").isGitHubApp, "prefix wins over a wrong saved label")
        XCTAssertFalse(GitHubToken(accessToken: "ghp_abc", kind: "app").isGitHubApp)
        XCTAssertTrue(GitHubToken(accessToken: "x", kind: "app").isGitHubApp)
    }
}

final class Clock2: @unchecked Sendable { var t = Date(timeIntervalSince1970: 2_000_000) }
