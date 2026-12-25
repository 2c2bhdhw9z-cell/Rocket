import Foundation
import RocketCore

/// A tool a server offers, as the build computer read it.
struct ServerTool: Equatable, Identifiable {
    var name: String
    var description: String
    var label: String
    var pin: String
    var id: String { name }
}

/// What the build computer found in a skill before it's added.
struct SkillReview: Equatable {
    var name: String
    var description: String
    var hasScripts: Bool
    var warnings: [String]
    var verdict: String
    var reasons: [String]
    var pin: String
}

enum SkillSource: Equatable {
    case github(String)
    case zip(Data)
    case files([String: Data])

    var body: [String: Any] {
        switch self {
        case .github(let u): return ["githubUrl": u.trimmingCharacters(in: .whitespacesAndNewlines)]
        case .zip(let d): return ["zipB64": d.base64EncodedString(), "source": "files"]
        case .files(let f): return ["files": f.map { ["path": $0.key, "b64": $0.value.base64EncodedString()] }, "source": "files"]
        }
    }
}

/// Adding connected tools (remote servers), web services and skills from the phone (step 9, rules 66-71).
extension AppModel {
    func loadIntegrations() async {
        guard !demo, let repo = dataRepo else { return }
        if let f = try? await repo.integrations() {
            integrations = f
            try? await buildComputer.applyIntegrations(f)
        }
    }

    /// Stores the key as an E2B Secret (write-only, injected only for this host). Keys never go to rocket-data.
    private func storeKey(_ key: String, for item: Integration) async throws {
        guard let e2bKey = Keychain.get(.e2bKeysProjectKey) else { throw FriendlyError("Add your E2B key in Settings first.") }
        let e2b = E2BAPI(apiKey: e2bKey)
        let names = try await e2b.secretNames()
        if !names.contains(item.secretName), names.count >= 10 {
            throw FriendlyError("E2B holds 10 keys per project and all 10 are used. Remove a service that has a key first.")
        }
        try await e2b.putSecret(item.secretName, value: key)
        Keychain.set(key, account: "int.\(item.id)")
    }

    /// Opens the build computer's internet to this one server, then asks it what tools it has.
    func checkServer(_ draft: Integration, key: String?) async throws -> (server: String?, tools: [ServerTool]) {
        guard let url = draft.url, IntegrationCheck.check(url: url) == nil else { throw FriendlyError(IntegrationCheck.check(url: draft.url ?? "") ?? "That isn't a web address.") }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet. Open a project first.") }
        var probe = draft
        if let key, !key.isEmpty { try await storeKey(key, for: draft); probe.hasKey = true }
        probe.projects = ["_check"]
        var trial = integrations
        trial.items.removeAll { $0.id == draft.id }
        trial.items.append(probe)
        try await buildComputer.applyIntegrations(trial)
        defer { Task { try? await buildComputer.applyIntegrations(integrations) } }
        let r = try await buildComputer.call("POST", "/integrations/mcp/inspect", ["url": url])
        let name = (r["server"] as? [String: Any])?["name"] as? String
        let tools = ((r["tools"] as? [[String: Any]]) ?? []).compactMap { t -> ServerTool? in
            guard let n = t["name"] as? String else { return nil }
            return ServerTool(name: n, description: t["description"] as? String ?? "", label: t["label"] as? String ?? n, pin: t["pin"] as? String ?? "")
        }
        return (name, tools)
    }

    /// Saves to rocket-data/integrations.json and opens the build computer's internet to it.
    func saveIntegration(_ draft: Integration, key: String?, tools: [ServerTool]) async throws {
        if let c = IntegrationCheck.check(url: draft.url ?? draft.baseUrl ?? "") { throw FriendlyError(c) }
        var item = draft
        if let key, !key.isEmpty {
            try await storeKey(key, for: draft)
            item.hasKey = true
        }
        if draft.kind == .mcp { item.pins = Dictionary(tools.map { ($0.name, $0.pin) }, uniquingKeysWith: { a, _ in a }) }
        if demo { integrations.items.removeAll { $0.id == item.id }; integrations.items.append(item); return }
        guard let repo = dataRepo else { throw FriendlyError("Sign in to GitHub first.") }
        let final = item
        integrations = try await repo.updateIntegrations("rocket: add \(item.name)") { f in
            f.items.removeAll { $0.id == final.id }
            f.items.append(final)
        }
        try await buildComputer.applyIntegrations(integrations)
        if bcReady, let login = user?.login { _ = try? await buildComputer.call("POST", "/data/open", ["owner": login]) }
    }

    func setIntegration(_ id: String, project slug: String, on: Bool) async {
        guard let i = integrations.items.firstIndex(where: { $0.id == id }) else { return }
        var p = Set(integrations.items[i].projects)
        if on { p.insert(slug) } else { p.remove(slug) }
        integrations.items[i].projects = p.sorted()
        guard !demo, let repo = dataRepo else { return }
        do {
            let projects = integrations.items[i].projects
            integrations = try await repo.updateIntegrations("rocket: \(on ? "use" : "stop using") \(integrations.items[i].name) in \(slug)") { f in
                if let j = f.items.firstIndex(where: { $0.id == id }) { f.items[j].projects = projects }
            }
            try await buildComputer.applyIntegrations(integrations)
            if bcReady, let login = user?.login { _ = try? await buildComputer.call("POST", "/data/open", ["owner": login]) }
        } catch { show(error) }
    }

    func removeIntegration(_ id: String) async {
        let name = integrations.items.first { $0.id == id }?.name ?? "a service"
        integrations.items.removeAll { $0.id == id }
        guard !demo, let repo = dataRepo else { return }
        do {
            integrations = try await repo.updateIntegrations("rocket: remove \(name)") { $0.items.removeAll { $0.id == id } }
            try await buildComputer.applyIntegrations(integrations)
            if bcReady, let login = user?.login { _ = try? await buildComputer.call("POST", "/data/open", ["owner": login]) }
        } catch { show(error) }
    }

    // MARK: Rules (sent in full with every request)

    func loadRules(_ slug: String) async throws -> String {
        if demo { return "Big readable buttons.\nUse the club's green and gold.\nScores always show the home team first." }
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        return (try await buildComputer.call("GET", "/projects/\(slug)/rules"))["text"] as? String ?? ""
    }

    func saveRules(_ slug: String, _ text: String) async throws {
        if demo { return }
        try await ensureOpen(slug)
        try await buildComputer.call("PUT", "/projects/\(slug)/rules", ["text": text])
    }

    // MARK: OneProvider key

    func loadKeyBalance() async {
        guard !demo, let key = Keychain.get(.oneproviderKey) else { return }
        if let b = try? await KeyBalance.fetch(key: key) {
            keyBalance = b
            if let usd = b.balanceUsd {
                prepaidFuel.saw(usd)
                UserDefaults.standard.set(try? JSONCoding.encoder.encode(prepaidFuel), forKey: "prepaidFuel")
            }
        }
    }

    // MARK: On this iPhone

    func phoneRequested(_ r: PhoneRequest) {
        if r.tool == "canvas_file_get" || r.tool == "canvas_file_put" { Task { await canvasFileForBuildComputer(r) }; return }
        if r.tool == "github_repos" { Task { await reposForBuildComputer(r) }; return }
        // A command needs the project's computer and it started fresh: its own address goes on the build computer's
        // internet rules (rule 2), the same as opening the Preview tab. No sheet, it just happens.
        if r.tool == "preview_network" {
            Task {
                do {
                    try await buildComputer.allowPreviewHost(r.input["host"] ?? "")
                    answerPhone(r, ok: true, result: "connected", error: nil, files: nil)
                } catch {
                    answerPhone(r, ok: false, result: nil, error: (error as? FriendlyError)?.message ?? error.localizedDescription, files: nil)
                }
            }
            return
        }
        // Looking something up for the AI (web search, a web page, a Canvas link): no sheet, it just happens.
        if r.tool == "web_fetch" {
            Task {
                let out = await WebFetch.run(r.input["url"] ?? "")
                answerPhone(r, ok: out.ok, result: out.result, error: out.error, files: nil)
            }
            return
        }
        guard let group = r.group, PhoneGroup.on.contains(group) else {
            answerPhone(r, ok: false, result: nil, error: "That's switched off under On this iPhone.", files: nil); return
        }
        if r.needsSheet { phoneRequest = r; return }
        Task { let out = await PhoneTools.run(r); answerPhone(r, ok: out.ok, result: out.result, error: out.error, files: nil) }
    }

    /// The build computer has git only, so the phone lists the repositories your sign-in reaches (names only).
    private func reposForBuildComputer(_ r: PhoneRequest) async {
        guard let api else { answerPhone(r, ok: false, result: nil, error: "Not signed in to GitHub on the phone.", files: nil); return }
        do {
            let names = try await api.reachableRepos()
            let json = (try? JSONSerialization.data(withJSONObject: names)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            answerPhone(r, ok: true, result: json, error: nil, files: nil)
        } catch {
            answerPhone(r, ok: false, result: nil, error: (error as? FriendlyError)?.message ?? error.localizedDescription, files: nil)
        }
    }

    /// The build computer has git only (rule 50), so the phone reads and uploads Canvas release files for it,
    /// and only for a project you opened (its own repo and the "canvas" release).
    private func canvasFileForBuildComputer(_ r: PhoneRequest) async {
        guard let api, let login = user?.login, r.input["owner"] == login,
              let repo = r.input["repo"], projects.projects.contains(where: { $0.repo == repo }) else {
            answerPhone(r, ok: false, result: nil, error: "That isn't one of your Rocket projects.", files: nil); return
        }
        do {
            if r.tool == "canvas_file_get" {
                guard let ref = r.input["assetRef"], ref.allSatisfy(\.isNumber) else { throw FriendlyError("That isn't a Canvas file.") }
                let rel = try await api.canvasRelease(owner: login, repo: repo)
                guard (rel.assets ?? []).contains(where: { String($0.id) == ref }) else { throw FriendlyError("That file isn't on this project's Canvas.") }
                let data = try await api.downloadAsset(owner: login, repo: repo, id: ref)
                guard data.count <= 3_500_000 else { throw FriendlyError("That file is over 3.5 MB, too big to send to the build computer.") }
                answerPhone(r, ok: true, result: nil, error: nil, files: [["name": ref, "b64": data.base64EncodedString()]])
            } else {
                guard let name = r.input["name"], let b64 = r.input["b64"], let data = Data(base64Encoded: b64) else { throw FriendlyError("The file didn't arrive.") }
                let rel = try await api.canvasRelease(owner: login, repo: repo)
                let safe = name.replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "/", with: "-")
                let asset = try await api.uploadAsset(release: rel, name: "\(UUID().uuidString.prefix(8))-\(safe)", data: data, contentType: "application/octet-stream")
                answerPhone(r, ok: true, result: "{\"assetRef\":\"\(asset.id)\",\"size\":\(data.count)}", error: nil, files: nil)
            }
        } catch let f as FriendlyError { answerPhone(r, ok: false, result: nil, error: f.message, files: nil) }
        catch { answerPhone(r, ok: false, result: nil, error: "GitHub didn't answer just now.", files: nil) }
    }

    func answerPhone(_ r: PhoneRequest, ok: Bool, result: String?, error: String?, files: [[String: String]]?) {
        if phoneRequest?.id == r.id { phoneRequest = nil }
        guard !demo else { return }
        var body: [String: Any] = ["ok": ok]
        if let result { body["result"] = result }
        if let error { body["error"] = error }
        if let files { body["files"] = files }
        Task { do { try await buildComputer.call("POST", "/phone/\(r.id)", body) } catch { show(error) } }
    }

    // MARK: Skills

    func reviewSkill(_ source: SkillSource) async throws -> SkillReview {
        guard bcReady else { throw FriendlyError("Your build computer isn't connected yet. Open a project first.") }
        let r = try await buildComputer.call("POST", "/skills/review", source.body)
        let meta = r["meta"] as? [String: Any] ?? [:]
        let works = r["works"] as? [String: Any] ?? [:]
        let warnings = ((r["findings"] as? [[String: Any]]) ?? []).map { f in
            "\(f["file"] as? String ?? ""): \(f["detail"] as? String ?? "")"
        }
        return SkillReview(name: meta["name"] as? String ?? "skill", description: meta["description"] as? String ?? "",
                           hasScripts: r["hasScripts"] as? Bool ?? false, warnings: warnings,
                           verdict: works["verdict"] as? String ?? "works", reasons: works["reasons"] as? [String] ?? [],
                           pin: r["pin"] as? String ?? "")
    }

    /// scope "global" puts it in rocket-data for every project; "project" commits it to that app's .rocket/skills.
    func installSkill(_ source: SkillSource, review: SkillReview, slug: String?) async throws {
        var body = source.body
        body["approvedPin"] = review.pin
        body["scope"] = slug == nil ? "global" : "project"
        if let slug { body["slug"] = slug }
        _ = try await buildComputer.call("POST", "/skills/install", body)
        await loadSkills(slug)
    }
}


/// One part of what goes with every chat message, for the context meter's breakdown.
struct ContextPart: Identifiable, Equatable {
    var id: String
    var tokens: Int

    var label: String {
        switch id {
        case "messages": return "Chat messages"
        case "work": return "Work: files read, commands run"
        case "instructions": return "Instructions"
        case "rules": return "Your Rules and notes"
        case "canvas": return "Canvas list"
        case "notes": return "Project notes"
        case "remember": return "Remembered items"
        case "skills": return "Skills list"
        case "database": return "Database layout"
        case "tools": return "Tool list"
        default: return id
        }
    }
}

extension AppModel {
    /// Everything except the chat itself, measured by the build computer (about 4 characters a token).
    func loadContextParts(_ slug: String) async {
        if demo {
            contextParts[slug] = [.init(id: "instructions", tokens: 180), .init(id: "rules", tokens: 420), .init(id: "canvas", tokens: 610),
                                  .init(id: "notes", tokens: 1_350), .init(id: "remember", tokens: 2_900), .init(id: "skills", tokens: 380),
                                  .init(id: "database", tokens: 260), .init(id: "tools", tokens: 2_100)]
            return
        }
        guard bcReady, (try? await ensureOpen(slug)) != nil,
              let r = try? await buildComputer.call("GET", "/projects/\(slug)/context"),
              let rows = r["parts"] as? [[String: Any]] else { return }
        contextParts[slug] = rows.compactMap { row in
            guard let id = row["id"] as? String, let t = row["tokens"] as? Int else { return nil }
            return ContextPart(id: id, tokens: t)
        }
    }
}
