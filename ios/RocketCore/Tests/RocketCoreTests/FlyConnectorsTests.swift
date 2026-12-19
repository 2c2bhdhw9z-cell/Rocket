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

    func testNewSettingsRunWithoutAsking() {
        XCTAssertEqual(Settings().runMode, RunMode.autoRun)
    }
}
