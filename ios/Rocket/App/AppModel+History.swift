import Foundation
import RocketCore

extension AppModel {
    /// Saves one file as a single commit (a checkpoint) on the project's branch, or its own repo.
    func saveFile(_ project: Project, path: String, text: String, sha: String?) async throws {
        if demo { return }
        guard let api, let owner = repoOwner(project) else { throw FriendlyError("Sign in to GitHub to save files.") }
        let name = (path as NSString).lastPathComponent
        _ = try await api.saveCode(owner: owner, repo: project.repo, path: path, text: text,
                                   sha: sha, message: "rocket: save \(name)", branch: project.branch)
    }

    /// Checkpoints for the History sheet, newest first.
    func history(_ slug: String) async throws -> [Checkpoint] {
        if demo { return DemoData.checkpoints }
        guard await buildComputer.ensureReady(self) else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        let r = try await buildComputer.call("GET", "/projects/\(slug)/history")
        return ((r["checkpoints"] as? [[String: Any]]) ?? []).compactMap { Self.checkpoint($0) }
    }

    func restoreCheckpoint(_ slug: String, sha: String) async throws {
        if demo { return }
        guard await buildComputer.ensureReady(self) else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        _ = try await buildComputer.call("POST", "/projects/\(slug)/restore", ["sha": sha])
        addLocalMessage("Went back to checkpoint \(sha.prefix(7)). It's saved as a new checkpoint, so you can go forward again.", to: slug)
    }

    /// The error list in rocket-data, optionally for one project.
    func problems(slug: String? = nil) async throws -> [Problem] {
        if demo { return DemoData.problems.filter { slug == nil || $0.slug == slug } }
        guard await buildComputer.ensureReady(self) else { throw FriendlyError("Your build computer isn't connected yet.") }
        var path = "/problems"
        if let slug, !slug.isEmpty { path += "?slug=\(slug)" }
        let r = try await buildComputer.call("GET", path)
        return ((r["problems"] as? [[String: Any]]) ?? []).compactMap { Self.problem($0) }
    }

    /// Takes back an "Allow this tool" grant so the next use asks again.
    func revokeAllowance(integrationId: String, tool: String, project: String) {
        guard let i = integrations.items.firstIndex(where: { $0.id == integrationId }) else { return }
        integrations.items[i].allowed.removeAll { $0.tool == tool && $0.project == project }
        let left = integrations.items[i].allowed
        if demo { return }
        guard let repo = dataRepo else { return }
        Task {
            do {
                integrations = try await repo.updateIntegrations("rocket: revoke \(tool)") { f in
                    if let j = f.items.firstIndex(where: { $0.id == integrationId }) { f.items[j].allowed = left }
                }
            } catch { show(error) }
        }
    }

    /// Runs the Quick Build checklist for a milestone (after the 1–3 items have been shown).
    func buildQuickChecklist(_ slug: String, _ milestoneId: String) async {
        await startJob(slug, "/milestones/quick-build", ["id": milestoneId, "autoRun": settings.runMode != .askFirst], say: "Start the checklist.")
    }

    private static func checkpoint(_ o: [String: Any]) -> Checkpoint? {
        guard let sha = o["sha"] as? String, !sha.isEmpty else { return nil }
        return Checkpoint(sha: sha, at: date(o["at"]) ?? .distantPast, subject: o["subject"] as? String ?? sha)
    }

    private static func problem(_ o: [String: Any]) -> Problem? {
        guard let message = o["message"] as? String, !message.isEmpty else { return nil }
        return Problem(at: date(o["at"]) ?? .distantPast, job: o["job"] as? String, kind: o["kind"] as? String,
                       message: message, slug: o["slug"] as? String)
    }

    private static func date(_ raw: Any?) -> Date? {
        if let s = raw as? String {
            return ISO8601DateFormatter().date(from: s)
                ?? ISO8601DateFormatter().date(from: s.replacingOccurrences(of: " ", with: "T"))
        }
        if let n = raw as? Double { return Date(timeIntervalSince1970: n) }
        return nil
    }
}
