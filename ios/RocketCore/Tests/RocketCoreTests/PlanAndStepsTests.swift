import XCTest
@testable import RocketCore

/// 26 Dec: "Build this plan" sat under "I can't populate your Plan tab yet", and "Worked 10s" opened on an empty box.
final class PlanAndStepsTests: XCTestCase {
    func testAnAnswerIsNotAPlan() {
        XCTAssertFalse(PlanReply.hasPlan("I checked again. I still don’t have access to the Roadmap milestone controls, so I can’t populate your Plan tab yet. Nothing has been changed."))
        XCTAssertFalse(PlanReply.hasPlan("Milestone 1 is in progress, 8 to go."))
        XCTAssertFalse(PlanReply.hasPlan("It started in 2026. 2 people play it."))
        XCTAssertFalse(PlanReply.hasPlan("Run this:\n```\n1. not a step\n2. not a step\n```"))
        XCTAssertFalse(PlanReply.hasPlan(""))
    }

    func testQuestionsAreNotAPlan() {
        XCTAssertFalse(PlanReply.hasPlan("Before I plan it:\n\n1. **Style**\n   Which one do you want? I'd pick pixel art.\n2. How many players? I'd say one."))
    }

    func testNumberedStepsAreAPlan() {
        XCTAssertTrue(PlanReply.hasPlan("Here's the plan:\n\n1. Add a scores table so results are kept.\n2. Show it on the home screen.\n\nShall I go ahead? Tap Build this plan."))
        XCTAssertTrue(PlanReply.hasPlan("1) Make the button green, because it's your club's colour."))
        XCTAssertTrue(PlanReply.hasPlan("**1.** Save games\n**2.** Load games"))
        XCTAssertTrue(PlanReply.hasPlan("### Step 1: Save games\nWrites a file.\n\n### Step 2: Load games\nReads it."))
        // One open question among the steps doesn't make it less of a plan.
        XCTAssertTrue(PlanReply.hasPlan("1. Add sound\n2. Add music\n3. Add a volume slider (or a switch?)"))
    }

    func testStepsSavedOnThePlanTabAreBuiltFromThere() {
        let text = "Your Plan tab now has:\n1. First playable\n2. Save games"
        XCTAssertFalse(PlanReply.hasPlan(text, steps: [ChatStep(kind: "tool", name: "milestone_add", ok: true)]))
        XCTAssertTrue(PlanReply.hasPlan(text, steps: [ChatStep(kind: "tool", name: "milestone_add", ok: false), ChatStep(kind: "tool", name: "milestone_list", ok: true)]))
    }

    func testStepsNobodyCanSeeAreLeftOut() {
        for blank in ["", " \n", "<!-- -->", "\u{200B}", "**\u{2060}**", "\n\n<!-- a\nb -->\n", "<!-- cut off"] {
            XCTAssertTrue(StepLines.isBlank(ChatStep(kind: "thought", text: blank)), "\(blank.debugDescription)")
        }
        XCTAssertTrue(StepLines.isBlank(ChatStep(kind: "note")))
        XCTAssertFalse(StepLines.isBlank(ChatStep(kind: "tool", name: "bash")))
        for seen in ["Hi", "👍", "**Checking the files**\n\n<!-- -->", "<!-- --> 3", "你好"] {
            XCTAssertFalse(StepLines.isBlank(ChatStep(kind: "thought", text: seen)), seen)
        }
        let steps = [ChatStep(kind: "thought", text: "<!-- -->"), ChatStep(kind: "thought", text: "**Checking the files**\n\n<!-- -->"), ChatStep(kind: "tool", name: "bash", input: "echo '<!-- -->'")]
        XCTAssertEqual(StepLines.shown(steps), [ChatStep(kind: "thought", text: "**Checking the files**"), steps[2]])
    }

    private func m(_ id: String, _ text: String, _ at: TimeInterval, _ role: Role = .owner) -> ChatMessage {
        ChatMessage(id: id, threadId: "x", parentId: nil, role: role, provenance: role == .owner ? .owner : .agent, text: text, createdAt: Date(timeIntervalSince1970: at))
    }

    func testAChatThatWasOnlyOnThisPhoneStaysWhenLaterMessagesAreSaved() {
        // The computer saved nothing until its storage was open again; the messages before that are only here.
        let local = [m("a", "Clone it", 10), m("b", "Cloned", 20, .assistant), m("c", "Try now.", 30), m("d", "I can't", 40, .assistant), m("e", "Try now.", 50), m("f", "Done", 60, .assistant)]
        let saved = [m("e", "Try now.", 51), m("f", "Done", 60, .assistant)]
        XCTAssertEqual(ChatMerge.merge(saved: saved, local: local).map(\.id), ["a", "b", "c", "d", "e", "f"])
        // A gap in the middle too.
        XCTAssertEqual(ChatMerge.merge(saved: [local[0], local[1]] + saved, local: local).map(\.id), ["a", "b", "c", "d", "e", "f"])
        // The same reply under another id (its words tell) is still one message, checkpoint line or not.
        XCTAssertEqual(ChatMerge.merge(saved: saved, local: [local[4], m("z", "Done\n\nSaved as a checkpoint (abc1234).", 61, .assistant)]).map(\.id), ["e", "f"])
    }
}
