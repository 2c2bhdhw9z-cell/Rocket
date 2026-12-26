import Testing
@testable import RocketCore

@Suite struct RunOutcomeTests {
    @Test func cloneOrAnswerIsNotANewVersion() {
        #expect(!RunOutcome.madeNewVersion(commitSha: "abc1234", tools: ["list_repos", "clone_repo"]))
        #expect(!RunOutcome.madeNewVersion(commitSha: "abc1234", tools: ["read_file", "list_files"]))
        #expect(!RunOutcome.madeNewVersion(commitSha: nil, tools: ["write_file"]))
    }

    @Test func aBuildThatChangedTheAppIsANewVersion() {
        #expect(RunOutcome.madeNewVersion(commitSha: "abc1234", tools: ["read_file", "write_file"]))
        #expect(RunOutcome.madeNewVersion(commitSha: "abc1234", tools: ["clone_repo", "write_file"]))
        #expect(RunOutcome.madeNewVersion(commitSha: "abc1234", tools: []))
        // Only an attached photo was saved: the app is as it was, whatever the AI ran to look around.
        #expect(!RunOutcome.madeNewVersion(commitSha: "abc1234", tools: ["bash"], appChanged: false))
    }

    @Test func plainStepLabels() {
        #expect(RunOutcome.stepLabel(tool: "list_repos", ok: true) == "Listed your repos")
        #expect(RunOutcome.stepLabel(tool: "clone_repo", ok: true, detail: "Copied 2c2bhdhw9z-cell/Continuum- into Continuum-/ (40 files and folders).") == "Cloned Continuum-")
        #expect(!RunOutcome.stepLabel(tool: "clone_repo", ok: true).contains("✓"))
    }

    @Test func aQuestionNeverShowsBuilding() {
        // Looking, searching and reading (the steps for "How far along is Cboy") are not building.
        #expect(!RunOutcome.changesFiles(tools: ["canvas_search", "list_repos", "search_files", "list_files", "read_file"]))
        #expect(!RunOutcome.changesFiles(tools: []))
        #expect(!RunOutcome.changesFiles(tools: ["canvas_add", "milestone_add", "clone_repo"]))
        #expect(RunOutcome.changesFiles(tools: ["read_file", "write_file"]))
        #expect(RunOutcome.changesFiles(tools: ["run_command"]))
        #expect(RunOutcome.stepLabel(tool: "search_files", ok: true) == "Searched the project")
    }
}
