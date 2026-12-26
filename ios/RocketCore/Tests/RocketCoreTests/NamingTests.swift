import XCTest
@testable import RocketCore

/// 25 Dec: a pelican on a bike was called "Single Self Contained", "What’s your current model." became "What S Your".
final class NamingTests: XCTestCase {
    func testTheStandInSaysWhatTheThingIsNeverHowTheRequestBegins() {
        let cases = [
            ("Make a single self-contained HTML file with a 3D pelican riding a bike at sunset.", "3D Pelican Riding a Bike"),
            ("make me an app that tracks my runs", "Tracks My Runs"),
            ("Hey, can you build me a simple tip calculator for iPhone?", "Tip Calculator for iPhone"),
            ("I want a shared grocery list with my wife", "Shared Grocery List"),
            ("Create a website for my dog walking business", "Dog Walking Business"),
            ("i need to make a budget planner so I can save", "Budget Planner"),
            ("Build a game called Pixel Runner", "Game Called Pixel Runner"),
        ]
        for (asked, name) in cases { XCTAssertEqual(Naming.standIn(for: asked), name, asked) }
    }

    func testARequestThatDoesntSayWhatToMakeIsANewApp() {
        for asked in ["What’s your current model.", "Run this and tell me what happens", "hello", "What model are you?", "", "📷",
                      "Clone my Rocket repo", "make it a", "Make a simple app", "Can you have a look at this?"] {
            XCTAssertEqual(Naming.standIn(for: asked), "New App", asked)
        }
    }

    func testStandInsStayShort() {
        let n = Naming.standIn(for: "Build a tremendously complicated intergalactic transportation scheduling dashboard")
        XCTAssertLessThanOrEqual(n.count, 40)
        XCTAssertEqual(n, "Tremendously Complicated Intergalactic")
    }

    func testNamesOfBuild208AreRecognised() {
        XCTAssertTrue(Naming.isFirstWords("What S Your", of: "What’s your current model."))
        XCTAssertTrue(Naming.isFirstWords("Single Self Contained", of: "Make a single self-contained HTML page with a pelican"))
        XCTAssertTrue(Naming.isFirstWords("Run This And", of: "Run this and tell me\n📎 1 photo"))
        XCTAssertFalse(Naming.isFirstWords("Pelican", of: "Make a single self-contained HTML page with a pelican"))
    }

    func testAnAppTakesTheAIsNameOnceAndAnOwnersNameNever() {
        var p = Project(slug: "new-app", name: "New App", repo: "rocket-data", branch: "project/new-app", nameSource: .draft)
        XCTAssertTrue(p.needsName)
        // Named after a question: better than New App, but the app itself isn't known yet.
        XCTAssertTrue(p.takeName("Which AI Model This Is", instead: "New App", settled: false))
        XCTAssertTrue(p.needsName)
        XCTAssertTrue(p.takeName("Pelican Riding a Bike", instead: "Which AI Model This Is", settled: true))
        XCTAssertFalse(p.needsName)
        XCTAssertEqual([p.slug, p.branch, p.repo], ["new-app", "project/new-app", "rocket-data"])

        // Renamed while the AI was thinking.
        XCTAssertFalse(p.takeName("Bird on a Bike", instead: "New App", settled: true))
        XCTAssertEqual(p.name, "Pelican Riding a Bike")
        // Typed by the owner, even when it is the very same text.
        p.nameSource = NameSource.owner.rawValue
        XCTAssertFalse(p.needsName)
        XCTAssertFalse(p.takeName("Bird on a Bike", instead: "Pelican Riding a Bike", settled: true))
    }

    func testOnlyRocketsOwnChatTitlesAreStandIns() {
        func chat(_ t: String, _ s: NameSource? = nil) -> ChatThread { ChatThread(id: "x", projectSlug: "p", title: t, titleSource: s) }
        for t in ["First chat", "New chat", "Chat", "First chat (part 2)", "Fork 1 of Pelican scene", "Fork"] { XCTAssertTrue(chat(t).needsName, t) }
        for t in ["Pelican scene (part 2)", "Chat about fonts", "Forks and knives", "Feathers"] { XCTAssertFalse(chat(t).needsName, t) }
        XCTAssertFalse(chat("New chat", .owner).needsName)
        XCTAssertFalse(chat("Pelican scene", .ai).needsName)
        XCTAssertTrue(chat("Which AI model this is", .draft).needsName)
    }

    func testAForkIsNamedFromWhatIsNewInIt() {
        func m(_ r: Role, _ t: String) -> ChatMessage { ChatMessage(threadId: "f", parentId: nil, role: r, provenance: .owner, text: t) }
        let list = [m(.owner, "Make a pelican"), m(.assistant, "Done"), m(.system, "Forked from “Pelican scene”."), m(.owner, "Try it at night")]
        XCTAssertEqual(Naming.messages(list).map(\.text), ["Try it at night"])
        XCTAssertEqual(Naming.messages(Array(list.prefix(2))).count, 2)
    }

    /// Opening an app reads its chats from GitHub, which may not have the new name yet.
    func testAFreshListKeepsNamesThatAreStillBeingSaved() {
        func chat(_ id: String, _ t: String, _ s: NameSource? = nil) -> ChatThread { ChatThread(id: id, projectSlug: "p", title: t, titleSource: s) }
        let local = [chat("a", "Pelican scene", .ai), chat("b", "My chat", .owner), chat("c", "New chat", .draft), chat("d", "Old AI name", .ai)]
        let saved = [chat("a", "First chat"), chat("b", "Some idea", .draft), chat("c", "Renamed on the iPad", .owner), chat("d", "Typed elsewhere", .owner), chat("e", "First chat")]
        XCTAssertEqual(saved.keepingNames(of: local).map(\.title), ["Pelican scene", "My chat", "Renamed on the iPad", "Typed elsewhere", "First chat"])
    }

    func testSmallJobsUseTheLightestThinking() {
        XCTAssertEqual(Thinking.lightest(for: "claude-opus-5-5", catalog: []), "low")
        XCTAssertNil(Thinking.lightest(for: "some-model", catalog: ["some-model", "some-model-thinking"]))
    }

    func testNamesOfThingsBroughtIn() {
        XCTAssertEqual(Naming.fromFile("tip-calculator-main"), "Tip Calculator")
        XCTAssertEqual(Naming.fromFile("my_iOS_app"), "My iOS App")
        XCTAssertEqual(Naming.fromFile("main"), "Main")
        XCTAssertEqual(Naming.fromFile(""), "Imported App")
    }

    /// The list of apps written by build 208 (no name_source) and by a newer version (an unknown one) both still open.
    func testTheAppListStillOpensWithoutOrWithAnUnknownSource() throws {
        let old = #"{"projects":[{"archived":false,"branch":"project/what-s-your","created_at":"2026-12-25T07:58:43Z","mode":"quick","name":"What S Your","pinned":false,"repo":"rocket-data","slug":"what-s-your","updated_at":"2026-12-25T07:58:43Z"}]}"#
        let a = try JSONCoding.decoder.decode(ProjectsIndex.self, from: Data(old.utf8))
        XCTAssertNil(a.projects[0].nameSource)
        XCTAssertFalse(a.projects[0].needsName)
        let newer = old.replacingOccurrences(of: #""name":"What S Your""#, with: #""name":"What S Your","name_source":"someone""#)
        XCTAssertEqual(try JSONCoding.decoder.decode(ProjectsIndex.self, from: Data(newer.utf8)).projects[0].nameSource, "someone")
        var b = a
        b.projects[0].nameSource = NameSource.ai.rawValue
        XCTAssertTrue(String(decoding: try JSONCoding.encoder.encode(b), as: UTF8.self).contains(#""name_source" : "ai""#))
    }

    func testANewAppIsSavedOnceWithItsModeAndWhoNamedIt() async throws {
        let fake = FakeGitHub()
        let data = RocketDataRepo(api: GitHubAPI(token: "t", transport: fake), owner: "me")
        let p = try await data.createProject(name: "New App", mode: .quick, nameSource: .draft)
        let saved = try await data.projects().projects
        XCTAssertEqual(saved.map(\.slug), [p.slug])
        XCTAssertEqual(saved[0].mode, .quick)
        XCTAssertTrue(saved[0].needsName)
    }
}
