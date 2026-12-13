import XCTest
@testable import RocketCore

final class ChatContextTests: XCTestCase {
    private func msgs(_ n: Int) -> [ChatMessage] {
        (0..<n).map { ChatMessage(id: "m\($0)", threadId: "t", parentId: nil, role: $0 % 2 == 0 ? .owner : .assistant, provenance: .owner, text: String(repeating: "a", count: 400)) }
    }

    func testHiddenMessagesLeaveTheChat() {
        var chat = ChatThread(id: "t", projectSlug: "p", title: "x"); chat.hidden = ["m1"]
        XCTAssertEqual(ChatContext.visible(msgs(3), chat: chat).map(\.id), ["m0", "m2"])
    }

    func testCompactedStartShowsAsOneSummaryRow() {
        var chat = ChatThread(id: "t", projectSlug: "p", title: "x"); chat.compactSummary = "Goals."; chat.compactedThrough = "m3"
        let v = ChatContext.visible(msgs(6), chat: chat)
        XCTAssertEqual(v.map(\.id), ["compact-m3", "m4", "m5"])
        XCTAssertEqual(v[0].role, .summary)
        XCTAssertTrue(v[0].text.contains("Goals."))
    }

    func testCompactKeepsTheLatestSix() {
        let c = ChatContext.compactable(msgs(10))
        XCTAssertEqual(c?.throughId, "m3")
        XCTAssertEqual(c?.older.count, 4)
        XCTAssertNil(ChatContext.compactable(msgs(6)))
    }

    func testMeasuredTokensPlusAnEstimateForNewerMessages() {
        let v = msgs(4)
        let r = ChatContext.used(measured: 50_000, measuredCount: 3, visible: v, fixedParts: 9_000)
        XCTAssertTrue(r.measured)
        XCTAssertEqual(r.tokens, 50_100)
        let e = ChatContext.used(measured: nil, measuredCount: 0, visible: v, fixedParts: 9_000)
        XCTAssertFalse(e.measured)
        XCTAssertEqual(e.tokens, 9_000 + Compaction.estimateTokens(v.map(\.text).joined(separator: "\n")))
    }

    func testWindowComesFromTheCatalogWhenTheListHasNone() {
        XCTAssertEqual(ChatContext.window(model: "claude-fable-5", listed: []), 1_000_000)
        XCTAssertEqual(ChatContext.window(model: "claude-haiku-4-5-thinking", listed: []), 200_000)
        XCTAssertEqual(ChatContext.window(model: "unknown-x", listed: []), Compaction.defaultContext)
        XCTAssertEqual(ChatContext.short(1_000_000), "1M"); XCTAssertEqual(ChatContext.short(12_400), "12K"); XCTAssertEqual(ChatContext.short(1_250), "1.2K")
    }

    func testCodeBlocksSplitOut() {
        let s = "Here:\n```swift\nlet a = 1\n```\nDone."
        XCTAssertEqual(MessageSegment.split(s), [.text("Here:"), .code(language: "swift", code: "let a = 1"), .text("Done.")])
        XCTAssertEqual(MessageSegment.split("plain"), [.text("plain")])
    }
}
