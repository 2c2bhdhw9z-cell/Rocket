import Foundation

/// Words and icons for the chat's step list ("Working for 36s" while it runs, "Worked for 1m 12s" on the reply).
public enum StepLines {
    /// The verb in front of what a tool step was about ("Read" src/App.tsx), and its SF Symbol.
    public static func verb(tool: String) -> (verb: String, icon: String) {
        switch tool {
        case "read_file": return ("Read", "doc.text")
        case "write_file": return ("Edited", "pencil")
        case "delete_file": return ("Deleted", "trash")
        case "run_command", "bash": return ("Ran", "terminal")
        case "edit_file": return ("Edited", "pencil")
        case "agent": return ("Sub-agent", "person.2")
        case "list_files": return ("Listed", "folder")
        case "search_files": return ("Searched", "magnifyingglass")
        case "web_search": return ("Searched the web", "globe")
        case "web_open": return ("Opened", "safari")
        case "clone_repo": return ("Cloned", "square.and.arrow.down")
        case "list_repos": return ("Listed your repos", "list.bullet")
        case "search_old_messages": return ("Searched earlier messages", "text.magnifyingglass")
        case "skill_open": return ("Read the skill", "book")
        case "checklist_write": return ("Wrote the checklist", "checklist")
        case "spec_write": return ("Wrote the plan", "doc.plaintext")
        case "write_migration": return ("Changed the database", "cylinder")
        case "milestone_list": return ("Checked the plan", "map")
        case "milestone_add", "milestone_update", "milestone_status", "milestone_delete", "milestone_reorder": return ("Updated the plan", "map")
        // Each Canvas step says what happened to which card (the owner asked, 19 Dec): the card's title follows.
        case "canvas_list", "canvas_search": return ("Looked at the Canvas", "square.on.square")
        case "canvas_open", "canvas_compare": return ("Opened on the Canvas", "square.on.square")
        case "canvas_add": return ("Added to the Canvas", "plus.square.on.square")
        case "canvas_remove": return ("Removed from the Canvas", "minus.square")
        case "canvas_update": return ("Changed on the Canvas", "square.on.square")
        case "canvas_about": return ("Wrote what the app is", "square.on.square")
        case "canvas_tidy": return ("Tidied the Canvas", "square.grid.2x2")
        case "canvas_copy_to_project": return ("Copied from the Canvas", "square.and.arrow.down")
        case "view_image": return ("Looked at", "photo")
        default:
            if tool.hasPrefix("phone_") { return (RunOutcome.stepLabel(tool: tool, ok: true), "iphone") }
            return (RunOutcome.stepLabel(tool: tool, ok: true), "puzzlepiece.extension")
        }
    }

    /// The steps with something to see. Some models' thinking is only an empty comment (`<!-- -->`) or invisible
    /// characters: opening "Worked 10s" on it showed an empty box (26 Dec).
    public static func shown(_ steps: [ChatStep]) -> [ChatStep] {
        steps.filter { !isBlank($0) }.map { s in
            guard s.kind != "tool", let text = s.text, text.contains("<!--") else { return s }
            var s = s
            s.text = text.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            return s
        }
    }

    /// Nothing a reader would see. It stops at the first visible character, so it's cheap on a long thought.
    public static func isBlank(_ step: ChatStep) -> Bool {
        if step.kind == "tool" { return (step.name ?? "").isEmpty }
        var rest = Substring(step.text ?? "")
        while let c = rest.first {
            if rest.hasPrefix("<!--") {
                guard let end = rest.range(of: "-->") else { return true }
                rest = rest[end.upperBound...]
                continue
            }
            let hidden = c.isWhitespace || "*_#>~`-".contains(c)
                || c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .format || $0.properties.generalCategory == .control }
            if !hidden { return false }
            rest = rest.dropFirst()
        }
        return true
    }

    /// Tool steps whose target is better left out (it repeats the verb, or is an id nobody reads).
    public static func showsTarget(tool: String) -> Bool {
        !tool.hasPrefix("milestone_") && !["canvas_list", "canvas_search", "canvas_about", "canvas_tidy"].contains(tool) && tool != "checklist_write"
    }

    /// "Thought 4 times, ran 3 commands, read 4 files": what the run did, counted.
    public static func summary(_ steps: [ChatStep]) -> String? {
        let tools = steps.filter { $0.kind == "tool" }.compactMap(\.name)
        let thoughts = steps.filter { $0.kind == "thought" }.count
        guard !tools.isEmpty || thoughts > 0 else { return nil }
        func n(_ names: Set<String>) -> Int { tools.filter { names.contains($0) }.count }
        func plural(_ k: Int, _ one: String, _ many: String) -> String { "\(k) \(k == 1 ? one : many)" }
        var parts: [String] = []
        if thoughts > 0 { parts.append("thought " + (thoughts == 1 ? "once" : "\(thoughts) times")) }
        let ran = n(["run_command", "bash"]), read = n(["read_file"]), edited = n(["write_file", "edit_file", "delete_file"])
        let searched = n(["search_files", "list_files", "search_old_messages"]), web = n(["web_search", "web_open"])
        if ran > 0 { parts.append("ran " + plural(ran, "command", "commands")) }
        if read > 0 { parts.append("read " + plural(read, "file", "files")) }
        if edited > 0 { parts.append("edited " + plural(edited, "file", "files")) }
        if searched > 0 { parts.append("searched " + plural(searched, "time", "times")) }
        if web > 0 { parts.append("used the web " + plural(web, "time", "times")) }
        let added = n(["canvas_add"]), removed = n(["canvas_remove"])
        let other = tools.count - ran - read - edited - searched - web - added - removed
        if other > 0 { parts.append(plural(other, "other step", "other steps")) }
        // What happened on the Canvas is always said, never folded into "other steps".
        var canvas: [String] = []
        if added > 0 { canvas.append("added \(added) to the Canvas") }
        if removed > 0 { canvas.append("removed \(removed) from the Canvas") }
        guard let first = parts.first ?? canvas.first else { return nil }
        let rest = (parts.isEmpty ? [] : Array(parts.dropFirst().prefix(3))) + (parts.isEmpty ? Array(canvas.dropFirst()) : canvas)
        return ([first.prefix(1).uppercased() + first.dropFirst()] + rest).joined(separator: ", ")
    }

    /// 9s, 1m 12s, 1h 4m.
    public static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}
