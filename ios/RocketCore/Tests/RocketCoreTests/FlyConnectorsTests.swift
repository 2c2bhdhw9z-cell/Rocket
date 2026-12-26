import XCTest
@testable import RocketCore

final class FlyConnectorsTests: XCTestCase {
    let json = """
    {"available":[
      {"provider":"notion","name":"Notion","description":"Pages and databases","categories":["productivity"],"setupUrl":"https://fly.io/n","authKind":"oauth","ai":false},
      {"provider":"slack","name":"Slack (User)","description":"Messages","categories":["communication"],"ai":false},
      {"provider":"linear","name":"Linear","description":"Issues","categories":["productivity","developer-tools"],"ai":false},
      {"provider":"openai","name":"OpenAI","description":"GPT models","categories":["ai-inference"],"ai":true},
      {"provider":"anthropic","name":"Anthropic","description":"Claude models","categories":["ai-inference"],"ai":true}
    ],"connected":[
      {"id":"AI1","provider":"custom_api","name":"Custom API","description":"Rocket: OneProvider","categories":[],"gatewayBaseUrl":"https://g/custom_api/AI1","ai":false,"rocket":true},
      {"id":"L1","provider":"linear","name":"Linear","account":"Owner","description":"","categories":["productivity"],"gatewayBaseUrl":"https://g/linear/L1","ai":false,"rocket":false,"usage":"curl …"},
      {"id":"A1","provider":"anthropic","name":"Anthropic","description":"","categories":["ai-inference"],"gatewayBaseUrl":"https://g/anthropic/A1","ai":true,"rocket":false}
    ]}
    """

    func testCatalogSplitsServicesFromAIProvidersAndHidesRocketsOwn() throws {
        let c = try XCTUnwrap(FlyCatalog.parse(Data(json.utf8)))
        XCTAssertEqual(c.yours.map(\.id), ["L1", "A1"])
        XCTAssertEqual(c.yourAIProviders.map(\.provider), ["anthropic"])
        XCTAssertEqual(c.yourServices.map(\.provider), ["linear"])
        // Connected first, then by name; AI providers never in the services list.
        XCTAssertEqual(c.services(category: nil, query: "").map(\.provider), ["linear", "notion", "slack"])
        XCTAssertEqual(c.services(category: "productivity", query: "").map(\.provider), ["linear", "notion"])
        XCTAssertEqual(c.services(category: nil, query: "messag").map(\.provider), ["slack"])
        XCTAssertEqual(c.aiProviders().map(\.provider), ["anthropic", "openai"])
        XCTAssertEqual(c.serviceCategories, ["productivity", "communication", "developer-tools"])
        XCTAssertEqual(FlyCatalog.title(category: "storage-databases"), "Databases & storage")
    }

    func testTheNameRocketSuggestsIsNotAnAccount() {
        XCTAssertNil(FlyConnection(id: "V", provider: "custom_api", name: "Vilao AI", account: "rocket-ai-api.vilao.ai", gatewayBaseUrl: "https://g/V").connectedAs)
        XCTAssertEqual(FlyConnection(id: "L", provider: "linear", name: "Linear", account: "Owner", gatewayBaseUrl: "https://g/L").connectedAs, "Owner")
    }

    func testModelIdsFromAConnectedProvider() {
        let id = FlyModels.id(connection: "A1-x_y", model: "meta-llama/Llama-5")
        XCTAssertEqual(id, "fly/A1-x_y/meta-llama/Llama-5")
        XCTAssertEqual(FlyModels.split(id)?.connection, "A1-x_y")
        XCTAssertEqual(FlyModels.split(id)?.model, "meta-llama/Llama-5")
        XCTAssertNil(FlyModels.split("claude-opus-5-5"))
        XCTAssertEqual(ModelName.maker(FlyModels.id(connection: "A1", model: "claude-opus-5-5")), "Anthropic")
        XCTAssertEqual(ModelName.pretty(FlyModels.id(connection: "A1", model: "gpt-6.3-astra")), ModelName.pretty("gpt-6.3-astra"))
    }

    func testCanvasStepsSayWhatHappened() {
        XCTAssertEqual(StepLines.verb(tool: "canvas_add").verb, "Added to the Canvas")
        XCTAssertEqual(StepLines.verb(tool: "canvas_remove").verb, "Removed from the Canvas")
        XCTAssertTrue(StepLines.showsTarget(tool: "canvas_remove"))
        let steps = [ChatStep(kind: "tool", name: "canvas_add"), ChatStep(kind: "tool", name: "canvas_add"), ChatStep(kind: "tool", name: "canvas_remove"), ChatStep(kind: "tool", name: "bash")]
        XCTAssertEqual(StepLines.summary(steps), "Ran 1 command, added 2 to the Canvas, removed 1 from the Canvas")
    }

    func testWindowOfAModelFromAConnectedProvider() {
        let vilao = ProviderModel(id: FlyModels.id(connection: "V1", model: "gpt-6.3-astra"), contextLength: 872_000)
        XCTAssertEqual(ChatContext.window(model: vilao.id, listed: [vilao]), 872_000)
        let listed = ModelCatalog.parse(Data(#"{"data":[{"id":"m","max_context_length":1000000}]}"#.utf8))
        XCTAssertEqual(listed.first?.contextLength, 1_000_000)
    }

    func testAReplyIsNeverShownTwice() {
        let t0 = Date(timeIntervalSince1970: 1000)
        let saved = [ChatMessage(id: "r1", threadId: "x", parentId: nil, role: .assistant, provenance: .agent, text: "Orbitra is ready", commitSha: "abc", createdAt: t0)]
        // The phone's own copy has the checkpoint line and a later time: still the same message.
        let local = [ChatMessage(id: "r1", threadId: "x", parentId: nil, role: .assistant, provenance: .agent, text: "Orbitra is ready\n\nSaved as a checkpoint (abc).", commitSha: "abc", createdAt: t0.addingTimeInterval(2)),
                     ChatMessage(id: "o2", threadId: "x", parentId: "r1", role: .owner, provenance: .owner, text: "next", createdAt: t0.addingTimeInterval(5))]
        XCTAssertEqual(ChatMerge.merge(saved: saved, local: local).map(\.id), ["r1", "o2"])
        let lines = ChatLines.parse(Data(#"{"id":"r9","thread_id":"x","role":"assistant","provenance":"agent","text":"here","created_at":"2026-12-19T21:00:00Z","files":[{"id":"f1","name":"Orbitra.ipa","size":1021952}]}"#.utf8), threadId: "x")
        XCTAssertEqual(lines.first?.files?.first?.name, "Orbitra.ipa")
    }

    func testAMessageFromTheSameSecondAsTheLastReplyIsKept() {
        // Restored from the phone's file, times are whole seconds: a message sent right after a reply has the same one.
        let t0 = Date(timeIntervalSince1970: 1000)
        let saved = [ChatMessage(id: "r1", threadId: "x", parentId: nil, role: .assistant, provenance: .agent, text: "Done", createdAt: t0)]
        let local = saved + [ChatMessage(id: "o2", threadId: "x", parentId: "r1", role: .owner, provenance: .owner, text: "next", createdAt: t0)]
        XCTAssertEqual(ChatMerge.merge(saved: saved, local: local).map(\.id), ["r1", "o2"])
    }

    func testChatFromRocketsComputerIsReadOnceEach() throws {
        let row = #"{"id":"m1","thread_id":"x","parent_id":null,"role":"owner","provenance":"owner","text":"build it","commit_sha":null,"created_at":"2026-12-19T21:00:00Z"}"#
        let body = try JSONSerialization.jsonObject(with: Data("[\(row),\(row),{\"odd\":1},7]".utf8)) as? [Any]
        let lines = ChatLines.parse(rows: body ?? [], threadId: "x")
        XCTAssertEqual(lines.map(\.id), ["m1"])
        XCTAssertEqual(lines.first?.text, "build it")
    }

    func testChatsKeptOnThePhoneComeBackTheSame() throws {
        // Project slugs and chat ids are dictionary keys: they must survive the file unchanged.
        let m = ChatMessage(id: "a", threadId: "club-scores", parentId: nil, role: .assistant, provenance: .agent, text: "hi", commitSha: "abc",
                            createdAt: Date(timeIntervalSince1970: 1000), steps: [ChatStep(kind: "tool", name: "bash", ok: true)], workedMs: 5)
        let kept = ["club-scores": [m], "3F2A-chatId": [m]]
        XCTAssertEqual(try JSONCoding.decoder.decode([String: [ChatMessage]].self, from: JSONCoding.encoder.encode(kept)), kept)
    }

    func testRunsPickedUpAfterTheAppWasClosed() throws {
        let json = #"[{"id":"j1","slug":"demo","kind":"quick","threadId":"c1","startedAt":1766181600000},{"id":"j2","slug":"_intelligence","kind":"intelligence"},{"id":"j3","slug":"demo","kind":"skill_draft"},{"id":"j4","slug":"shop","kind":"build_all","threadId":null,"startedAt":null}]"#
        let runs = LiveRun.list(try JSONSerialization.jsonObject(with: Data(json.utf8)))
        XCTAssertEqual(runs, [LiveRun(id: "j1", slug: "demo", threadId: "c1", startedAt: Date(timeIntervalSince1970: 1_766_181_600), building: false),
                              LiveRun(id: "j4", slug: "shop", threadId: nil, startedAt: nil, building: true)])
    }

    func testPricesThatArentNumbersAreDropped() {
        let m = ModelCatalog.parse(Data(#"{"data":[{"id":"x","pricing":{"prompt":"nan","completion":"inf"}},{"id":"y","pricing":{"prompt":"0.000001","completion":"0.000002"}}]}"#.utf8))
        XCTAssertNil(m.first { $0.id == "x" }?.price.flatMap { $0.input.isFinite ? nil : $0 })
        XCTAssertEqual(m.first { $0.id == "y" }?.price?.input ?? 0, 1, accuracy: 0.0001)
    }

    func testNewSettingsRunWithoutAsking() {
        XCTAssertEqual(Settings().runMode, RunMode.autoRun)
    }
}
