import Foundation

/// What Rocket tells you when you're not looking (rule 29): the words and buttons of each local notification.
public struct AlertPlan: Equatable, Sendable {
    public enum Kind: String, Sendable { case done, failed, needsYou = "needs_you", followUp = "follow_up" }
    public var kind: Kind
    public var title: String
    public var body: String
    /// Notifications group per project.
    public var thread: String
    public var id: String

    public init(kind: Kind, title: String, body: String, thread: String, id: String) {
        self.kind = kind; self.title = title; self.body = body; self.thread = thread; self.id = id
    }

    public static func done(project: String, slug: String, job: String, text: String) -> AlertPlan {
        AlertPlan(kind: .done, title: "\(project): done", body: short(text, or: "Your change is built."), thread: slug, id: "done-\(job)")
    }

    public static func failed(project: String, slug: String, job: String, text: String) -> AlertPlan {
        AlertPlan(kind: .failed, title: "\(project): didn't work", body: short(text, or: "The build didn't work.") + " You can go back to the last working version.",
                  thread: slug, id: "failed-\(job)")
    }

    public static func needsYou(project: String, slug: String, requestId: String, action: String, deletesData: Bool) -> AlertPlan {
        AlertPlan(kind: .needsYou, title: "\(project) needs you", body: deletesData
                  ? "Rocket wants to \(action). Deleting data can only be approved inside Rocket."
                  : "Rocket wants to \(action). Approve or not now.", thread: slug, id: "ask-\(requestId)")
    }

    public static func approvedFollowUp(project: String, slug: String, requestId: String, ok: Bool, approved: Bool) -> AlertPlan {
        let body = ok ? (approved ? "Approved, building again." : "Not now. Rocket skipped that and carries on.")
                      : "Couldn't reach your build computer: open Rocket to approve."
        return AlertPlan(kind: .followUp, title: project, body: body, thread: slug, id: "answer-\(requestId)")
    }

    static func short(_ s: String, or fallback: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return fallback }
        return t.count > 160 ? String(t.prefix(157)) + "…" : t
    }
}

/// The signing certificate's end date: warnings 30, 7 and 1 day ahead (plan, Part 4).
public enum CertificateWarning {
    public static func message(daysLeft: Int?) -> String? {
        guard let d = daysLeft, d <= 30 else { return nil }
        if d < 0 { return "Your signing certificate has ended. Get a new certificate, then do the Welcome back steps." }
        let when = d == 0 ? "today" : d == 1 ? "tomorrow" : "in \(d) days"
        return "Your signing certificate ends \(when). Get a new certificate, then do the Welcome back steps."
    }
    /// Which warning step (30, 7, 1) the day count is in, so a dismissed one comes back at the next step.
    public static func step(daysLeft: Int) -> Int { daysLeft <= 1 ? 1 : daysLeft <= 7 ? 7 : 30 }
}

/// What the background check-in found for one running job (GET /jobs/:id).
public enum CheckIn: Equatable, Sendable {
    case running, done(String), failed(String), waiting(requestId: String, actionHash: String, action: String, deletesData: Bool), gone

    public static func read(_ job: [String: Any]?) -> CheckIn {
        guard let job else { return .gone }
        if let w = job["waiting"] as? [String: Any], let r = w["requestId"] as? String, let h = w["actionHash"] as? String {
            return .waiting(requestId: r, actionHash: h, action: w["action"] as? String ?? "make a change", deletesData: w["deletesData"] as? Bool ?? false)
        }
        switch job["status"] as? String {
        case "done": return .done((job["message"] as? String) ?? (job["text"] as? String) ?? "")
        case "failed": return .failed(job["error"] as? String ?? "")
        default: return .running
        }
    }
}

/// A run still going on Rocket's computer (GET /jobs), picked up again after the app was closed.
public struct LiveRun: Equatable, Sendable {
    public var id: String
    public var slug: String
    public var threadId: String?
    public var startedAt: Date?
    /// It builds by its nature (a milestone, publishing), so it shows "Building" from the start.
    public var building: Bool

    /// Only runs that show in a project's chat: not page watching ("_…"), a skill draft (its own screen waits for it)
    /// or the daily helpers (quiet by design).
    public static func list(_ any: Any?) -> [LiveRun] {
        ((any as? [[String: Any]]) ?? []).compactMap { j in
            guard let id = j["id"] as? String, let slug = j["slug"] as? String, !slug.hasPrefix("_") else { return nil }
            let kind = j["kind"] as? String ?? ""
            guard kind != "skill_draft", kind != "helpers" else { return nil }
            return LiveRun(id: id, slug: slug, threadId: j["threadId"] as? String,
                           startedAt: (j["startedAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) },
                           building: ["publish", "retest", "next_step", "build_all"].contains(kind))
        }
    }
}

/// "Paused: this run's spending limit reached" → Carry on. What to resume.
public enum CapPause {
    /// A guided run (next step / Build All) resumes from its saved step; a chat carries on with a short note.
    public static func resumesJob(path: String) -> Bool { path.hasPrefix("/specs/") }
    public static let carryOn = "Carry on from where you stopped."
}
