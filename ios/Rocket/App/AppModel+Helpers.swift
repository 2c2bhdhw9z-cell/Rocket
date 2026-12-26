import Foundation
import RocketCore

/// Helpers (v2): the owner's check-and-report jobs, kept in the project's .rocket/hooks.json.
struct HelperItem: Identifiable, Equatable {
    enum When: String, CaseIterable, Identifiable {
        case afterTask = "after_task", afterScreenChange = "after_screen_change", manual, daily
        var id: String { rawValue }
        var title: String {
            switch self {
            case .afterTask: return "After each build"
            case .afterScreenChange: return "When a screen changes"
            case .manual: return "Only when I tap Run"
            case .daily: return "Once a day"
            }
        }
    }
    static let checks: [(command: String, title: String)] = [
        ("npm run build", "The app still builds"),
        ("npm test", "The tests pass"),
        ("npx tsc --noEmit", "No type mistakes"),
        ("npm run lint", "The code is tidy (lint)"),
    ]

    var id: String
    var name: String
    var when: When
    var check: String

    var json: [String: Any] { ["id": id, "name": name, "when": when.rawValue, "check": check] }
    init(id: String = UUID().uuidString.lowercased().prefix(8).description, name: String, when: When, check: String) {
        self.id = id; self.name = name; self.when = when; self.check = check
    }
    init?(_ o: [String: Any]) {
        guard let id = o["id"] as? String, let name = o["name"] as? String, let w = (o["when"] as? String).flatMap(When.init), let c = o["check"] as? String else { return nil }
        self.init(id: id, name: name, when: w, check: c)
    }
}

struct HelperRunItem: Identifiable, Equatable {
    var id: String { helperId + at }
    var helperId: String
    var name: String
    var at: String
    var ok: Bool
    var output: String
    init?(_ o: [String: Any]) {
        guard let h = o["id"] as? String, let n = o["name"] as? String, let at = o["at"] as? String, let ok = o["ok"] as? Bool else { return nil }
        helperId = h; name = n; self.at = at; self.ok = ok; output = o["output"] as? String ?? ""
    }
    init(helperId: String, name: String, at: String, ok: Bool, output: String) {
        self.helperId = helperId; self.name = name; self.at = at; self.ok = ok; self.output = output
    }
    var date: Date? { ISO8601DateFormatter.flexible(at) }
}

extension ISO8601DateFormatter {
    static func flexible(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

extension AppModel {
    func loadHelpers(_ slug: String) async throws -> ([HelperItem], [HelperRunItem]) {
        if demo {
            let now = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-1800))
            return ([HelperItem(id: "build", name: "The app still builds", when: .afterTask, check: "npm run build"),
                     HelperItem(id: "tests", name: "Scores tests pass", when: .afterScreenChange, check: "npm test"),
                     HelperItem(id: "types", name: "No type mistakes", when: .daily, check: "npx tsc --noEmit")],
                    [HelperRunItem(helperId: "tests", name: "Scores tests pass", at: now, ok: false, output: "FAIL src/addMatch.test.ts\n  saving keeps the match after reopening\nexit 1"),
                     HelperRunItem(helperId: "build", name: "The app still builds", at: now, ok: true, output: "built in 2.1s\nexit 0")])
        }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        let r = try await buildComputer.call("GET", "/projects/\(slug)/helpers")
        return (((r["helpers"] as? [[String: Any]]) ?? []).compactMap(HelperItem.init), ((r["runs"] as? [[String: Any]]) ?? []).compactMap(HelperRunItem.init))
    }

    func saveHelpers(_ slug: String, _ list: [HelperItem]) async throws {
        if demo { return }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        _ = try await buildComputer.call("PUT", "/projects/\(slug)/helpers", ["helpers": list.map(\.json)])
    }

    /// Run now (one helper, or all). The result line shows in the chat and in Helpers.
    func runHelpers(_ slug: String, id: String? = nil) async throws {
        if demo { return }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        var body: [String: Any] = [:]
        if let id { body["id"] = id }
        let r = try await buildComputer.call("POST", "/projects/\(slug)/helpers/run", body)
        if let job = r["jobId"] as? String { buildComputer.track(job, for: slug) }
    }

    /// Daily helpers when a project opens; the build computer skips them if they ran in the last 20 hours.
    func runDailyHelpers(_ slug: String) async {
        guard !demo, bcReady, (try? await ensureOpen(slug)) != nil else { return }
        _ = try? await buildComputer.call("POST", "/projects/\(slug)/helpers/run", ["daily": true])
    }

    // MARK: Intelligence (v2): watched public pages

    func loadIntelligence() async {
        if demo {
            intelligence = Intelligence.Snapshot(
                links: [.init(id: "a1", url: "https://www.leaguescores.example/fixtures", slug: "club-scores")],
                status: ["a1": .init(at: "2026-11-30T06:41:00Z", ok: true, changed: true)],
                notes: [.init(id: "n1", linkId: "a1", url: "https://www.leaguescores.example/fixtures", slug: "club-scores", at: "2026-11-30T09:12:00Z",
                              text: "The league site now shows live scores during matches and lets fans follow a team. Your app only shows final scores, so live updates could be the next thing to add.")])
            return
        }
        guard bcReady, let r = try? await buildComputer.call("GET", "/intelligence"),
              let data = try? JSONSerialization.data(withJSONObject: r),
              let snap = try? JSONDecoder().decode(Intelligence.Snapshot.self, from: data) else { return }
        intelligence = snap
    }

    func setWatched(_ slug: String, urls: [String]) async throws {
        if demo { return }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        _ = try await buildComputer.call("PUT", "/intelligence/watch", ["slug": slug, "urls": urls])
        if !urls.isEmpty { try await ensureIntelligenceWorkflow() }
        await loadIntelligence()
    }

    /// Puts the daily page-check job in rocket-data once (or when its recipe changes). No steps for the owner.
    func ensureIntelligenceWorkflow() async throws {
        guard !demo, let api, let owner = storageOwner else { return }
        let existing = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: Intelligence.workflowPath)
        if let e = existing, String(decoding: e.content, as: UTF8.self) == Intelligence.workflow() { return }
        do {
            _ = try await api.putFile(owner: owner, repo: RocketDataRepo.name, path: Intelligence.workflowPath, content: Data(Intelligence.workflow().utf8),
                                      message: "rocket: check watched pages daily", sha: existing?.sha)
        } catch let f as FriendlyError {
            throw FriendlyError("Rocket saved the links but couldn't set up the daily check." + ((f.detail + f.message).lowercased().contains("workflow") ? " Rocket's GitHub App needs the Workflows permission for this." : ""), action: "OK", detail: f.detail)
        }
    }

    /// When the app opens: turn any new page changes into notes (on the build computer, inside the cap).
    func writeIntelligenceNotes() async {
        guard !demo, bcReady, let body = try? aiBody("_intelligence") else { return }
        _ = try? await buildComputer.call("POST", "/intelligence/notes", body)
        await loadIntelligence()
    }

    /// "Plan a Better Version": a new card on that project's Roadmap.
    func planBetterVersion(_ note: Intelligence.Note) async throws {
        if demo { return }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        _ = try await buildComputer.call("POST", "/intelligence/plan", ["noteId": note.id])
        await loadIntelligence()
        await loadRoadmap(note.slug)
    }
}
