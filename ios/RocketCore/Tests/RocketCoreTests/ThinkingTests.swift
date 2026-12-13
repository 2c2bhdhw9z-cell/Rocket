import XCTest
@testable import RocketCore

final class ThinkingTests: XCTestCase {
    let catalog = ["claude-sonnet-5", "claude-sonnet-5-thinking", "claude-opus-4-8", "claude-haiku-4-5", "claude-haiku-4-5-thinking", "claude-opus-5-5", "gpt-5.6-terra", "gpt-5", "gemini-4-neon"]

    func testOpenAIGetsEffortLevelsWithMaxOnlyWhereSupported() {
        XCTAssertEqual(Thinking.choices(for: "gpt-5.6-terra", catalog: catalog).map(\.label), ["Low", "Medium", "High", "Max"])
        XCTAssertEqual(Thinking.choices(for: "gpt-5.6-terra", catalog: catalog).last?.effort, "xhigh")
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

    // Since 12 Dec every model gets the standard levels, even without a known switch (the service may ignore them).
    func testModelsWithoutAKnownSwitchStillGetTheStandardLevels() {
        XCTAssertEqual(Thinking.choices(for: "claude-sonnet-4-5", catalog: catalog).map(\.label), ["Low", "Medium", "High", "Max"])
        XCTAssertEqual(Thinking.choices(for: "gemini-4-neon", catalog: catalog).map(\.effort), ["low", "medium", "high", "xhigh"])
        XCTAssertTrue(Thinking.choices(for: "gemini-4-neon", catalog: catalog).allSatisfy { $0.modelId == "gemini-4-neon" })
        XCTAssertEqual(Thinking.resolve(model: "gemini-4-neon", catalog: catalog, remembered: "High")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "gemini-4-neon", catalog: catalog, remembered: nil)?.effort, "medium")
    }

    func testResolveRemembersAndFallsBackToTheModelsDefault() {
        XCTAssertEqual(Thinking.resolve(model: "gpt-5", catalog: catalog, remembered: "High")?.effort, "high")
        XCTAssertEqual(Thinking.resolve(model: "gpt-5", catalog: catalog, remembered: "Max")?.effort, "medium")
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
}
