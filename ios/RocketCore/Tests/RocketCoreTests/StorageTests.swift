import XCTest
@testable import RocketCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// GitHub with several accounts: repositories keep their id when they move, and the old address leads to the new one.
final class AccountsGitHub: HTTPTransport, @unchecked Sendable {
    struct Repo { var owner: String; var name: String; var files: [String: Data] = [:]; var hidden = false }
    var repos: [Int: Repo] = [:]
    var oldAddresses: [String: Int] = [:]
    var made = 0
    /// GitHub follows an old address only with the sign-in still on the request, which isn't certain on an iPhone.
    var followsMoves = true
    let lock = NSLock()

    @discardableResult
    func add(_ owner: String, id: Int, projects: [Project], deleted: [String] = []) -> Int {
        repos[id] = Repo(owner: owner, name: "rocket-data", files: [
            "settings.json": try! JSONCoding.encoder.encode(Settings()),
            "projects/index.json": try! JSONCoding.encoder.encode(ProjectsIndex(projects: projects)),
            "deleted.json": try! JSONCoding.encoder.encode(DeletedFile(projects: deleted)),
        ])
        return id
    }
    func move(_ id: Int, to owner: String) {
        oldAddresses["\(repos[id]!.owner)/\(repos[id]!.name)"] = id
        repos[id]!.owner = owner
    }

    func send(_ r: URLRequest) async throws -> HTTPResponse { answer(r) }

    private func answer(_ r: URLRequest) -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        func json(_ o: Any, _ s: Int = 200) -> HTTPResponse { HTTPResponse(status: s, headers: [:], body: try! JSONSerialization.data(withJSONObject: o)) }
        func about(_ id: Int) -> [String: Any] {
            ["id": id, "name": repos[id]!.name, "full_name": "\(repos[id]!.owner)/\(repos[id]!.name)", "private": true, "html_url": "x"]
        }
        let missing = json(["message": "Not Found"], 404)
        let path = r.url!.path, method = r.httpMethod ?? "GET"
        let parts = path.split(separator: "/").map(String.init)
        let body = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
        if path == "/user/installations" { return json(["installations": []]) }
        if path == "/user/repos", method == "GET" { return json(repos.filter { !$0.value.hidden }.keys.sorted().map(about)) }
        if path == "/user/repos", method == "POST" {
            made += 1
            repos[900 + made] = Repo(owner: "me", name: body["name"] as! String)
            oldAddresses["me/rocket-data"] = nil
            return json(about(900 + made), 201)
        }
        var id: Int?
        if parts.first == "repositories" { id = Int(parts[1]) }
        else if parts.first == "repos", parts.count >= 3 {
            id = repos.first { $0.value.owner == parts[1] && $0.value.name == parts[2] }?.key ?? (followsMoves ? oldAddresses["\(parts[1])/\(parts[2])"] : nil)
        }
        guard let id, let repo = repos[id], !repo.hidden else { return missing }
        guard parts.count > 4, parts[3] == "contents" else { return json(about(id)) }
        let file = parts[4...].joined(separator: "/")
        if method == "PUT" {
            repos[id]!.files[file] = Data(base64Encoded: body["content"] as! String)
            return json(["content": ["sha": "s"]], 201)
        }
        guard let d = repo.files[file] else { return missing }
        return json(["sha": "s", "content": d.base64EncodedString(), "encoding": "base64"])
    }
}

/// Finding rocket-data after it moved, and never putting an empty one in its place.
final class StorageTests: XCTestCase {
    /// A moved repository answers at its old address with a redirect: the sign-in goes along on GitHub, never to another host.
    func testRedirectKeepsTheSignInOnTheSameSiteOnly() {
        var asked = URLRequest(url: URL(string: "https://api.github.com/repos/me/rocket-data")!)
        asked.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
        func sent(_ to: String, already: String? = nil) -> String? {
            var r = URLRequest(url: URL(string: to)!)
            r.setValue(already, forHTTPHeaderField: "Authorization")
            return Redirects.next(r, after: asked).value(forHTTPHeaderField: "Authorization")
        }
        XCTAssertEqual(sent("https://api.github.com/repositories/7"), "Bearer secret")
        XCTAssertNil(sent("https://objects.githubusercontent.com/file", already: "Bearer secret"))
        XCTAssertNil(sent("http://api.github.com/repositories/7", already: "Bearer secret"))
        XCTAssertNil(sent("https://api.github.com:8443/repositories/7"))
    }

    let mine = Project(slug: "scores", name: "Scores", repo: "rocket-data", createdAt: Date(timeIntervalSince1970: 1_800_000_000), branch: "project/scores")

    private func open(_ gh: AccountsGitHub, _ m: RocketDataRepo.Memory, startOver: Bool = false) async throws -> (repo: RocketDataRepo, place: StoragePlace, result: RocketDataRepo.Bootstrap) {
        try await RocketDataRepo.open(api: GitHubAPI(token: "t", transport: gh), login: "me", memory: m, startOver: startOver)
    }
    private func refused(_ gh: AccountsGitHub, _ m: RocketDataRepo.Memory, file: StaticString = #filePath, line: UInt = #line) async throws -> RocketDataRepo.NotFound? {
        do { _ = try await open(gh, m); XCTFail("should stop", file: file, line: line); return nil } catch let e as RocketDataRepo.NotFound { return e }
    }

    func testAFirstSignInMakesOne() async throws {
        let gh = AccountsGitHub()
        let r = try await open(gh, .init())
        XCTAssertEqual(r.result, .created)
        XCTAssertEqual(r.place, StoragePlace(id: 901, owner: "me"))
    }

    func testTheUsualPlaceStaysTheUsualPlace() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 5, projects: [mine])
        let r = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(r.repo.owner, "me"); XCTAssertEqual(r.result, .welcomeBack); XCTAssertEqual(r.place.id, 5)
    }

    /// 25 Dec: the storage moved to an organization while the phone only knew it by the account's name.
    func testMovedToAnOrganizationIsFollowedByTheOldAddress() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 5, projects: [mine])
        gh.move(5, to: "club")
        let r = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(r.repo.owner, "club"); XCTAssertEqual(gh.made, 0)
        let there = try await r.repo.projects()
        XCTAssertEqual(there.projects.map(\.slug), ["scores"])
    }

    func testMovedIsRecognisedByThisPhonesProjectsWhenTheOldAddressDoesntLeadThere() async throws {
        let gh = AccountsGitHub()
        gh.followsMoves = false
        gh.add("me", id: 5, projects: [mine])
        gh.move(5, to: "club")
        let r = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(r.repo.owner, "club"); XCTAssertEqual(gh.made, 0)
    }

    func testMovedLaterIsFoundByItsId() async throws {
        let gh = AccountsGitHub()
        gh.followsMoves = false
        gh.add("elsewhere", id: 5, projects: [])
        let r = try await open(gh, .init(place: StoragePlace(id: 5, owner: "me")))
        XCTAssertEqual(r.place, StoragePlace(id: 5, owner: "elsewhere"))
    }

    /// Build 208 may already have made an empty one in the old place before this version is installed.
    func testAnEmptyOneInTheOldPlaceDoesntHideTheRealOne() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 9, projects: [])
        gh.add("club", id: 5, projects: [mine])
        let known = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(known.repo.owner, "club", "this phone still knows its projects")
        let e = try await refused(gh, .init(hadOne: true))
        XCTAssertEqual(e, .init(login: "me", elsewhere: "club", hasOther: true), "it doesn't, so it asks")
    }

    /// Someone else's storage shared with this account is never taken over by itself.
    func testANamesakeFromSomeoneElseIsOnlyOffered() async throws {
        let gh = AccountsGitHub()
        var theirs = mine; theirs.createdAt = mine.createdAt.addingTimeInterval(500)
        gh.add("friend", id: 7, projects: [theirs])
        let e = try await refused(gh, .init(projects: [mine]))
        XCTAssertEqual(e?.elsewhere, "friend")
        XCTAssertEqual(gh.made, 0)
    }

    func testOutOfReachIsSaidAndNothingIsMade() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 5, projects: [mine])
        gh.move(5, to: "club")
        gh.repos[5]!.hidden = true
        for m in [RocketDataRepo.Memory(projects: [mine]), .init(hadOne: true), .init(place: StoragePlace(id: 5, owner: "me"))] {
            let e = try await refused(gh, m)
            XCTAssertEqual(e, .init(login: "me"))
        }
        XCTAssertEqual(gh.made, 0)
    }

    func testOutOfReachWithAnEmptyOneInItsPlaceIsSaidToo() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 9, projects: [])
        let byProjects = try await refused(gh, .init(projects: [mine]))
        XCTAssertEqual(byProjects, .init(login: "me", hasOther: true))
        let byId = try await refused(gh, .init(place: StoragePlace(id: 5, owner: "me")))
        XCTAssertEqual(byId, .init(login: "me", hasOther: true))
    }

    /// Every app deleted from another phone: the storage is empty for a good reason.
    func testEmptyBecauseEverythingWasDeletedIsFine() async throws {
        let gh = AccountsGitHub()
        gh.add("me", id: 5, projects: [], deleted: ["scores"])
        let r = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(r.place.id, 5)
        gh.add("friend", id: 7, projects: [])
        let again = try await open(gh, .init(projects: [mine]))
        XCTAssertEqual(again.place.id, 5, "someone else's doesn't get in the way")
    }

    func testStartingOverIsTheOwnersChoice() async throws {
        let gh = AccountsGitHub()
        gh.add("club", id: 5, projects: [mine])
        let r = try await open(gh, .init(projects: [mine]), startOver: true)
        XCTAssertEqual(r.repo.owner, "me"); XCTAssertEqual(gh.made, 1)
        let again = try await open(gh, .init(place: r.place))
        XCTAssertEqual(again.repo.owner, "me", "and it's remembered")
    }

    func testAMissingStorageIsItsOwnOutcome() async {
        let me = GitHubUser(login: "me", id: 7)
        let out = await SignInFinish.run(cachedUser: me, fetchUser: { me }, load: { _ in throw RocketDataRepo.NotFound(login: "me") })
        guard case .storageMissing(let n, let u) = out else { return XCTFail("got \(out)") }
        XCTAssertEqual(n.login, "me"); XCTAssertEqual(u, me)
    }

    func testThePlaceIsRememberedPerAccount() {
        let d = UserDefaults(suiteName: "storage-tests")!
        defer { d.removePersistentDomain(forName: "storage-tests") }
        StoragePlace(id: 5, owner: "club").save("Me", d)
        XCTAssertEqual(StoragePlace.load("me", d), StoragePlace(id: 5, owner: "club"))
        XCTAssertNil(StoragePlace.load("other", d))
    }

    func testDeletingEverythingLooksInTheRightAccount() {
        let p = WipePlan.make(login: "me", projects: [mine], siteDescription: WipePlan.siteDescription, secretNames: [], supabaseRef: nil)
        XCTAssertEqual(p.owner(of: "rocket-data", login: "me", storage: "club"), "club")
        XCTAssertEqual(p.owner(of: "me.github.io", login: "me", storage: "club"), "me")
    }
}
