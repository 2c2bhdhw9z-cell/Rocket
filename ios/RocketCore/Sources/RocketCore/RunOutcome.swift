import Foundation

/// What a finished run did, judged from the tools it used, so the app knows whether to show "Version N is out".
public enum RunOutcome {
    /// Tools that only read, or copy something in, and never change the app itself.
    public static let readOnlyTools: Set<String> = [
        "clone_repo", "list_repos", "list_files", "read_file", "search_files", "search_old_messages", "milestone_list",
        "canvas_list", "canvas_open", "canvas_search", "canvas_compare", "skill_open", "view_image",
        "phone_calendar_events", "phone_reminders_list", "phone_contacts_pick", "phone_location_now",
    ]

    /// Tools that change the app's own files or build it.
    public static let changingTools: Set<String> = ["write_file", "edit_file", "delete_file", "run_command", "write_migration", "spec_write", "checklist_write"]

    /// True once a run has used a tool that changes the app (write, delete, command, migration…). A question answered with
    /// looking, searching and reading never counts, so the chat shows no "Building" for it.
    public static func changesFiles(tools: [String]) -> Bool {
        tools.contains { changingTools.contains($0) }
    }

    /// True when the run saved a checkpoint and at least one tool changed the project's own files
    /// (wrote, deleted, built, migrated…). A clone, an import or a plain answer is not a new version.
    /// `appChanged`: false when the build computer says the checkpoint only holds what came with the chat (a photo).
    public static func madeNewVersion(commitSha: String?, tools: [String], appChanged: Bool = true) -> Bool {
        guard commitSha != nil, appChanged else { return false }
        // No tool steps seen: keep the old behaviour and treat the checkpoint as a version.
        if tools.isEmpty { return true }
        return tools.contains { !readOnlyTools.contains($0) }
    }

    /// Plain-language label for a finished tool step ("Listed your repos", "Cloned Continuum-").
    public static func stepLabel(tool: String, ok: Bool, detail: String = "") -> String {
        let done: [String: String] = [
            "list_repos": "Listed your repos", "clone_repo": "Cloned a repo", "list_files": "Looked through the files", "search_files": "Searched the project",
            "read_file": "Read a file", "write_file": "Wrote a file", "delete_file": "Deleted a file",
            "run_command": "Ran a command", "search_old_messages": "Searched earlier messages",
            "milestone_list": "Checked the plan", "milestone_add": "Added a step to the plan",
            "milestone_update": "Updated the plan", "milestone_status": "Updated the plan", "milestone_reorder": "Reordered the plan",
            "milestone_delete": "Removed a step from the plan",
            "canvas_list": "Looked at the Canvas", "canvas_open": "Opened a Canvas item", "canvas_search": "Searched the Canvas",
            "canvas_add": "Added to the Canvas", "canvas_remove": "Removed from the Canvas", "skill_open": "Read a skill", "view_image": "Looked at a picture",
        ]
        var label = done[tool] ?? tool.replacingOccurrences(of: "_", with: " ").capitalized
        if tool == "clone_repo", ok, let folder = clonedFolder(detail) { label = "Cloned \(folder)" }
        if !ok { label = "Couldn't finish: " + label.prefix(1).lowercased() + label.dropFirst() }
        return label
    }

    /// "Copied owner/Continuum- into Continuum-/ (12 files…)" → "Continuum-".
    static func clonedFolder(_ detail: String) -> String? {
        guard let r = detail.range(of: #"into ([^/\s]+)/"#, options: .regularExpression) else { return nil }
        let s = String(detail[r]).dropFirst("into ".count)
        return String(s.dropLast())
    }
}
