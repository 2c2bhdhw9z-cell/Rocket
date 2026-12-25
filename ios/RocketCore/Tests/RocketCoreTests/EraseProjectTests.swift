import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import RocketCore

/// Deleting a project erases what rocket-data holds for it, and only that.
final class EraseProjectTests: XCTestCase {
    func seeded() -> MemoryGitHub {
        let gh = MemoryGitHub()
        gh.json("projects/index.json", ProjectsIndex(projects: [Project(slug: "garden", name: "Garden", repo: "rocket-data", branch: "project/garden"),
                                                                Project(slug: "garden-2", name: "Garden", repo: "rocket-data", branch: "project/garden-2")]))
        gh.json("projects/garden/chats.json", ChatsFile(chats: [ChatThread(id: "chat-b", projectSlug: "garden", title: "Not opened on this phone")]))
        gh.json("projects/garden/roadmap.json", Roadmap(milestones: [Milestone(id: "09876e4b-1111-2222-3333-444455556666", position: 0, title: "Home", description: "", threadId: "chat-m")]))
        var old = CanvasItem(kind: .picture, title: "a.png", assetRef: "11")
        old.versions = ["10"]
        gh.json("projects/garden/canvas.json", Canvas(items: [old, CanvasItem(kind: .picture, title: "shared.png", assetRef: "12"), CanvasItem(kind: .link, title: "x")]))
        gh.json("projects/garden/supabase.json", AppDataConfig(appId: "app1"))
        gh.json("projects/garden-2/canvas.json", Canvas(items: [CanvasItem(kind: .picture, title: "shared.png", assetRef: "12"), CanvasItem(kind: .picture, title: "own.png", assetRef: "13")]))
        for t in ["garden", "chat-b", "chat-m", "m-09876e4b-f7490720", "m-aaaaaaaa-f7490720", "garden-2"] { gh.files["threads/\(t)/1.jsonl"] = Data("{}\n".utf8) }
        gh.branches = ["project/garden", "project/garden-2"]
        gh.assets = [10, 11, 12, 13]
        gh.releases = ["live-backup-app1": 71, "live-backup-app2": 72, "canvas": 73]
        return gh
    }
    func repo(_ gh: MemoryGitHub) -> RocketDataRepo { RocketDataRepo(api: GitHubAPI(token: "t", transport: gh), owner: "me") }

    func assertGardenErased(_ gh: MemoryGitHub, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(gh.branches, ["project/garden-2"], file: file, line: line)
        XCTAssertEqual(gh.assets, [12, 13], "older versions go too; a file another app uses stays", file: file, line: line)
        XCTAssertEqual(Set(gh.releases.keys), ["live-backup-app2", "canvas"], file: file, line: line)
        XCTAssertEqual(gh.files.keys.sorted(), ["deleted.json", "projects/garden-2/canvas.json", "projects/index.json",
                                                "threads/garden-2/1.jsonl", "threads/m-aaaaaaaa-f7490720/1.jsonl"], file: file, line: line)
    }

    func testEverythingOfTheProjectGoesAndNothingElse() async throws {
        let gh = seeded()
        let left = try await repo(gh).removeProject("garden", chatIds: ["garden"])
        XCTAssertEqual(left.projects.map(\.slug), ["garden-2"])
        assertGardenErased(gh)
        let gone = try await repo(gh).deleted()
        XCTAssertEqual(gone.projects, ["garden"])
        XCTAssertEqual(gone.chats, ["chat-b", "chat-m", "garden", "m-09876e4b-f7490720"])
    }

    func testADeleteThatStopsHalfwayFinishesOnTheNextTry() async throws {
        for step in ["/releases/assets/11", "/releases/71", "/git/refs/heads/project/garden"] {
            let gh = seeded()
            gh.failOnce = step
            let first = await PendingDeletes.run([PendingDelete(kind: "project", slug: "garden", name: "Garden", due: .distantPast)], repo: repo(gh))
            XCTAssertEqual(first.left.count, 1, step)
            XCTAssertEqual(first.errors.count, 1, step)
            XCTAssertTrue(gh.files.keys.contains("projects/garden/canvas.json"), "still knows what to remove: \(step)")
            let second = await PendingDeletes.run(first.left, repo: repo(gh))
            XCTAssertTrue(second.left.isEmpty && second.errors.isEmpty, step)
            assertGardenErased(gh)
        }
    }

    func testRunningItAgainIsFine() async throws {
        let gh = seeded()
        try await repo(gh).removeProject("garden", chatIds: [])
        try await repo(gh).removeProject("garden", chatIds: [])
        assertGardenErased(gh)
    }

    func testAnUnsafeNameErasesNothing() async throws {
        for bad in ["", "..", "../main", "a/b", "Garden", "a?b", "garden\n"] {
            let gh = seeded()
            do { try await repo(gh).removeProject(bad, chatIds: []); XCTFail("\(bad) was accepted") } catch {}
            XCTAssertTrue(gh.deletes.isEmpty)
            XCTAssertNil(gh.files["deleted.json"])
        }
    }

    func testTheComputersCopyWaitsForTheApp() async {
        let p = PendingDelete(kind: "project", slug: "garden", chatIds: ["garden", "chat-b"], name: "Garden", due: .distantPast)
        let c = PendingDeletes.computerCopy(of: p)
        XCTAssertNotEqual(c.id, p.id)
        XCTAssertEqual(c.chatIds, p.chatIds)
        let r = await PendingDeletes.run([c], repo: repo(seeded()), all: true)
        XCTAssertEqual(r.left, [c])
        XCTAssertTrue(r.errors.isEmpty)
    }

    func testOldDeletedAppsAreFoundAndErasedAndLiveOnesNeverAre() async throws {
        let gh = seeded()
        gh.branches.formUnion(["project/what-model-are", "project/not-listed"])
        let none = try await repo(gh).leftovers()
        XCTAssertEqual(none, [], "nothing was deleted yet")
        try await repo(gh).markDeleted(projects: ["what-model-are", "long-gone"])
        let found = try await repo(gh).leftovers()
        XCTAssertEqual(found.map(\.name), ["What Model Are"], "only apps the owner deleted")

        do { try await repo(gh).eraseLeftover("garden"); XCTFail("erased a live app") } catch {}
        XCTAssertTrue(gh.deletes.isEmpty)
        try await repo(gh).eraseLeftover("what-model-are")
        XCTAssertEqual(gh.branches, ["project/garden", "project/garden-2", "project/not-listed"])
        XCTAssertNotNil(gh.files["projects/garden/chats.json"])
        let after = try await repo(gh).leftovers()
        XCTAssertEqual(after, [])
    }

    func testTheQuestionSaysWhatReallyHappens() {
        let branch = DeleteWords.message(Project(slug: "a", name: "A", repo: "rocket-data", branch: "project/a"), published: false)
        XCTAssertTrue(branch.contains("erases the app's code"))
        XCTAssertFalse(branch.contains("archived") || branch.contains("web page"))
        let own = DeleteWords.message(Project(slug: "a", name: "A", repo: "rocket-p-a"), published: true)
        XCTAssertTrue(own.contains("rocket-p-a, is archived and not deleted"))
        XCTAssertTrue(own.contains("web page stays up"))
    }
}
