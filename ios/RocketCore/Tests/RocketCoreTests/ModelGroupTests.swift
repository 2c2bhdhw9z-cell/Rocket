import XCTest
@testable import RocketCore

final class ModelGroupTests: XCTestCase {
    private let all = OneProviderCatalog.models.keys.sorted().map { ProviderModel(id: $0) }

    func testEveryCatalogModelLandsUnderARealCompanyWithALogo() {
        for m in all {
            let maker = ModelName.maker(m.id)
            XCTAssertNotEqual(maker, "Other", m.id)
            XCTAssertNotNil(ModelName.logos[maker], "\(m.id) → \(maker) has no logo")
        }
    }

    func testNoSectionIsJustOneModelUnlessThatCompanyHasOnlyOne() {
        let sections = ModelName.grouped(all)
        for s in sections where s.models.count == 1 {
            XCTAssertEqual(s.maker, "Kling", "only Kling has a single model in OneProvider's catalog; \(s.maker) has one: \(s.models[0].id)")
        }
        let names = sections.map(\.maker)
        for expected in ["Anthropic", "OpenAI", "Google", "xAI", "DeepSeek", "Qwen", "Moonshot (Kimi)", "Zhipu GLM", "MiniMax", "Xiaomi MiMo", "Kling"] {
            XCTAssertTrue(names.contains(expected), expected)
        }
        XCTAssertEqual(sections.first { $0.maker == "MiniMax" }?.models.map(\.id), ["minimax-m3.1-flash", "minimax-m3", "minimax-m2.7"])
        XCTAssertEqual(sections.first { $0.maker == "Xiaomi MiMo" }?.models.count, 2)
    }

    func testOwnerFieldWinsAndNamesComeFromTheCatalog() {
        XCTAssertEqual(ModelName.maker("some-model", ownedBy: "moonshotai"), "Moonshot (Kimi)")
        XCTAssertEqual(ModelName.maker("vendor/new-thing"), "Other")
        XCTAssertEqual(ModelName.pretty("mimo-v2.6-pro"), "MiMo V2.6 Pro")
        XCTAssertEqual(ModelName.pretty("minimax-m3"), "MiniMax M3")
        XCTAssertEqual(ModelName.pretty("claude-haiku-4-5-20251001"), "Claude Haiku 4.5")
        XCTAssertTrue(ModelName.newestFirst("gpt-6.2-sol", "gpt-6-sol"))
        XCTAssertTrue(ModelName.newestFirst("claude-opus-5-5", "claude-opus-4-8"))
    }
}
