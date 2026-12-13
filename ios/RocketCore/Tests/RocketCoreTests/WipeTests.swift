import XCTest
@testable import RocketCore

final class WipeTests: XCTestCase {
    func testOnlyRocketsOwnThingsAreListed() {
        let ps = [Project(slug: "club", name: "Club", repo: "rocket-p-club"), Project(slug: "side", name: "Side", repo: RocketDataRepo.name)]
        let p = WipePlan.make(login: "Brett", projects: ps, siteDescription: "Apps made with Rocket",
                              secretNames: ["rocket_github_basic", "stripe_live", "rocket_ai_openrouter"], supabaseRef: "abc")
        XCTAssertEqual(p.repos, [RocketDataRepo.name, "rocket-p-club"])
        XCTAssertEqual(p.siteRepo, "brett.github.io")
        XCTAssertEqual(p.secrets, ["rocket_ai_openrouter", "rocket_github_basic"])
        XCTAssertEqual(p.lines.count, 5)
        XCTAssertTrue(p.lines[0].hasPrefix("3 GitHub repositories"))
        // A github.io site Rocket didn't make is never touched.
        XCTAssertNil(WipePlan.make(login: "b", projects: [], siteDescription: "My blog", secretNames: [], supabaseRef: nil).siteRepo)
    }

    func testTypedConfirmation() {
        XCTAssertTrue(WipePlan.confirmed(" DELETE "))
        XCTAssertFalse(WipePlan.confirmed("delete"))
        var o = WipeOutcome(); o.done = ["a"]
        XCTAssertEqual(o.summary, "Everything is deleted.")
        o.left = [.init(what: "b", why: "x", link: nil)]
        XCTAssertTrue(o.summary.hasPrefix("Deleted 1 of 2"))
    }
}
