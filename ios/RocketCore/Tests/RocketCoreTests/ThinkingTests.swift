import XCTest
@testable import RocketCore

final class ThinkingTests: XCTestCase {
    let catalog = ["claude-sonnet-5", "claude-sonnet-5-thinking", "claude-opus-4-8", "claude-haiku-4-5", "claude-haiku-4-5-thinking", "claude-opus-5-5", "gpt-5.6-terra", "gpt-5", "gemini-4-neon"]

    func testOpenAIGetsEffortLevelsWithMaxOnlyWhereSupported() {
        XCTAssertEqual(Thinking.choices(for: "gpt-5.6-terra", catalog: catalog).map(\.label), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(Thinking.choices(for: "gpt-5.6-terra", catalog: catalog).last?.effort, "max")
        XCTAssertEqual(Thinking.choices(for: "gpt-6.3-astra", catalog: catalog).map(\.effort), ["low", "medium", "high", "xhigh", "max"])
        XCTAssertEqual(Thinking.choices(for: "gpt-5.5", catalog: catalog).map(\.label), ["Low", "Medium", "High", "X-High"])
        XCTAssertEqual(Thinking.choices(for: "gpt-5", catalog: catalog).map(\.label), ["Low", "Medium", "High"])
        XCTAssertTrue(Thinking.choices(for: "gpt-5", catalog: catalog).allSatisfy { $0.modelId == "gpt-5" })
    }

    func testClaudeGetsEffortLevelsWithMaxWhereSupported() {
        let c = Thinking.choices(for: "claude-sonnet-5", catalog: catalog)
        XCTAssertEqual(c.map(\.label), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(c.map(\.effort), ["low", "medium", "high", "xhigh", "max"])
        XCTAssertTrue(c.allSatisfy { $0.modelId == "claude-sonnet-5" })
        XCTAssertEqual(Thinking.choices(for: "claude-sonnet-5-thinking", catalog: catalog), c)
        XCTAssertEqual(Thinking.choices(for: "claude-opus-4-8", catalog: catalog).map(\.label), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(Thinking.choices(for: "claude-sonnet-4-6", catalog: catalog).map(\.label), ["Low", "Medium", "High", "Max"])
        XCTAssertEqual(Thinking.choices(for: "claude-opus-4-5", catalog: catalog).map(\.label), ["Low", "Medium", "High"])
    }

    func testOlderClaudeWithoutEffortSwitchesToItsThinkingModel() {
        let c = Thinking.choices(for: "claude-haiku-4-5", catalog: catalog)
        XCTAssertEqual(c.map(\.label), ["Standard", "Thinking"])
        XCTAssertEqual(c.map(\.modelId), ["claude-haiku-4-5", "claude-haiku-4-5-thinking"])
        XCTAssertTrue(c.allSatisfy { $0.effort == nil })
    }

    // Every model gets levels; one nobody lists gets Low, Medium and High (what OpenAI-style services take).
    func testModelsWithoutAKnownSwitchStillGetTheStandardLevels() {
        XCTAssertEqual(Thinking.choices(for: "claude-sonnet-4-5", catalog: catalog).map(\.label), ["Low", "Medium", "High"])
        XCTAssertEqual(Thinking.choices(for: "qwen3.7-plus", catalog: catalog).map(\.effort), ["low", "medium", "high"])
        XCTAssertTrue(Thinking.choices(for: "qwen3.7-plus", catalog: catalog).allSatisfy { $0.modelId == "qwen3.7-plus" })
        XCTAssertEqual(Thinking.resolve(model: "qwen3.7-plus", catalog: catalog, remembered: "High")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "qwen3.7-plus", catalog: catalog, remembered: nil)?.effort, "medium")
    }

    func testResolveRemembersAndFallsBackToTheModelsDefault() {
        XCTAssertEqual(Thinking.resolve(model: "gpt-5", catalog: catalog, remembered: "High")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "gpt-5", catalog: catalog, remembered: "Max")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "gpt-5", catalog: catalog, remembered: nil)?.effort, "medium")
        XCTAssertEqual(Thinking.resolve(model: "claude-sonnet-5", catalog: catalog, remembered: nil)?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "claude-opus-5-5", catalog: catalog, remembered: nil)?.effort, "medium")
        XCTAssertEqual(Thinking.resolve(model: "claude-sonnet-5", catalog: catalog, remembered: "Low")?.effort, "low")
        XCTAssertEqual(Thinking.resolve(model: "claude-haiku-4-5-thinking", catalog: catalog, remembered: nil)?.label, "Thinking")
        XCTAssertEqual(Thinking.resolve(model: "claude-haiku-4-5", catalog: catalog, remembered: "Thinking")?.modelId, "claude-haiku-4-5-thinking")
    }

    func testThinkingTwinsAreHiddenFromTheList() {
        XCTAssertEqual(Thinking.listed(catalog), ["claude-sonnet-5", "claude-opus-4-8", "claude-haiku-4-5", "claude-opus-5-5", "gpt-5.6-terra", "gpt-5", "gemini-4-neon"])
        XCTAssertEqual(Thinking.listed(["claude-haiku-4-5-thinking"]), ["claude-haiku-4-5-thinking"])
    }

    func testEachMakersOwnSettings() {
        func labels(_ id: String) -> [String] { Thinking.choices(for: id, catalog: catalog).map(\.label) }
        for id in ["deepseek-v4.1-flash", "deepseek-v4.1-flash-1017", "deepseek-v4-pro", "deepseek-v4-pro-0813"] {
            XCTAssertEqual(labels(id), ["Off", "Low", "High", "Max"], id)
        }
        XCTAssertEqual(Thinking.choices(for: "deepseek-v4.1-flash", catalog: catalog).map(\.effort), ["none", "low", "high", "max"])
        XCTAssertEqual(labels("deepseek-v4.1-flash-uncensored"), ["Low", "Medium", "High"])
        XCTAssertEqual(labels("kimi-k3.1-pro"), ["Low", "High", "Max"])
        XCTAssertEqual(labels("kimi-k3"), ["Low", "High", "Max"])
        XCTAssertEqual(labels("glm-5.4"), ["Low", "High", "Max"])
        XCTAssertEqual(labels("glm-5.2"), ["High", "Max"])
        XCTAssertEqual(labels("minimax-m4"), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(labels("grok-4.6"), ["Low", "Medium", "High", "X-High"])
        XCTAssertEqual(labels("grok-4.5"), ["Low", "Medium", "High"])
        XCTAssertEqual(labels("gemini-4-neon"), ["Low", "Medium", "High", "X-High"])
        XCTAssertEqual(labels("gemini-4-argon"), ["Low", "Medium", "High"])
        XCTAssertEqual(labels("gemini-3.6-flash"), ["Minimal", "Low", "Medium", "High"])
        XCTAssertEqual(labels("qwen3.8-max"), ["Off", "Low", "Medium", "High"])
        XCTAssertEqual(labels("mimo-v2.6-pro"), ["Off", "On"])
        XCTAssertEqual(labels("gpt-6.3-astra"), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(labels("claude-opus-5-5"), ["Low", "Medium", "High", "X-High", "Max"])
        XCTAssertEqual(labels("claude-fable-5-2"), ["Low", "Medium", "High", "X-High", "Max"])
        // Each one starts where its maker does when nothing is sent.
        XCTAssertEqual(Thinking.resolve(model: "deepseek-v4.1-flash", catalog: catalog, remembered: nil)?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "deepseek-v4.1-flash", catalog: catalog, remembered: "Medium")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "deepseek-v4.1-flash", catalog: catalog, remembered: "Max")?.effort, "max")
        XCTAssertEqual(Thinking.resolve(model: "kimi-k3.1-pro", catalog: catalog, remembered: nil)?.effort, "max")
        XCTAssertEqual(Thinking.resolve(model: "gemini-4-neon", catalog: catalog, remembered: nil)?.effort, "high")
    }

    func testTheServicesOwnListCoversModelsNobodyElseDocuments() {
        let listed = ["some-new-model": ["low", "high", "max"]]
        XCTAssertEqual(Thinking.choices(for: "some-new-model", catalog: catalog, listed: listed).map(\.label), ["Low", "High", "Max"])
        let models = ModelCatalog.parse(Data(#"{"data":[{"id":"glm-5.3","reasoning_efforts":["low","high","max"]},{"id":"kimi-k3","reasoning_efforts":null}]}"#.utf8))
        XCTAssertEqual(models.effortTable, ["glm-5.3": ["low", "high", "max"]])
    }
}
