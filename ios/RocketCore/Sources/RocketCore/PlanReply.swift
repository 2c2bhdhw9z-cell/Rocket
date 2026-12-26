import Foundation

/// Whether a reply given with Plan first on really holds a plan, so "Plan · Ready" and "Build this plan" never sit
/// under an answer, a question or a "can't do that" (26 Dec).
public enum PlanReply {
    /// A plan is numbered steps that say what changes (the build computer asks the AI to number nothing else). Steps
    /// saved on the Plan tab in the same run are built from there.
    public static func hasPlan(_ text: String, steps: [ChatStep] = []) -> Bool {
        if steps.contains(where: { $0.kind == "tool" && $0.name == "milestone_add" && $0.ok != false }) { return false }
        let all = numbered(text)
        let questions = all.filter { $0.contains("?") || $0.contains("？") }.count
        return all.count > questions * 2
    }

    /// Each numbered step with the lines that belong to it.
    static func numbered(_ text: String) -> [String] {
        var out: [String] = []
        var inStep = false, inCode = false, gap = false
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { inCode.toggle(); continue }
            if inCode { continue }
            if t.isEmpty { gap = true; continue }
            if isNumbered(t) {
                out.append(t); inStep = true
            } else if inStep, !gap || line.first?.isWhitespace == true {
                out[out.count - 1] += "\n" + t
            } else {
                inStep = false
            }
            gap = false
        }
        return out
    }

    /// "1. …", "2) …", "**3.** …", "## Step 4: …".
    private static func isNumbered(_ line: String) -> Bool {
        line.range(of: #"^[*_#\s]*(step\s+)?[0-9]{1,2}[*_]*[.):][*_]*\s+\S"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
