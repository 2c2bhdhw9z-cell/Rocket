import QuickLookThumbnailing
import UIKit
import Foundation
import Security
import RocketCore

/// A Guided Build spec as the build computer reports it (step 5).
struct SpecInfo: Equatable {
    struct Step: Equatable, Identifiable { var n: Int; var title: String; var done: Bool; var changes: String = ""; var check: String = ""; var notChecked: String? = nil; var id: Int { n } }
    static let parts = ["requirements", "design", "tasks"]
    static func title(_ part: String) -> String {
        switch part {
        case "requirements": return "What It Does"
        case "design": return "How It Looks & Works"
        default: return "Build Checklist"
        }
    }
    var specSlug: String
    var text: [String: String] = [:]
    var approved: Set<String> = []
    var kind = "feature"
    var tasks: [Step] = []

    /// The first part not yet approved: the only one that can be approved next.
    var nextToApprove: String? { Self.parts.first { !approved.contains($0) } }
    var allApproved: Bool { nextToApprove == nil }
    var remaining: Int { tasks.filter { !$0.done }.count }

    init(specSlug: String) { self.specSlug = specSlug }

    init?(json: [String: Any]) {
        guard let slug = json["specSlug"] as? String else { return nil }
        specSlug = slug
        for (k, v) in (json["parts"] as? [String: Any]) ?? [:] { if let t = v as? String { text[k] = t } }
        let st = json["status"] as? [String: Any] ?? [:]
        approved = Set(((st["approved"] as? [String: Any]) ?? [:]).keys)
        kind = st["kind"] as? String ?? "feature"
        tasks = ((json["tasks"] as? [[String: Any]]) ?? []).compactMap { t in
            guard let n = t["n"] as? Int, let title = t["title"] as? String else { return nil }
            return Step(n: n, title: title, done: t["done"] as? Bool ?? false, changes: t["changes"] as? String ?? "",
                        check: t["check"] as? String ?? "", notChecked: t["notChecked"] as? String)
        }
    }
}

struct SkillInfo: Equatable, Identifiable {
    var name: String
    var description: String
    var scope: String
    var trust: String
    var off: Bool
    var id: String { name }
}

extension SkillInfo {
    /// The built-in skills shipped inside Rocket (the repo's skills/ folder, copied in at build time),
    /// so Connectors and the chat's / list show them before the build computer has started.
    static let bundled: [SkillInfo] = {
        guard let dir = Bundle.main.url(forResource: "skills", withExtension: nil),
              let folders = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return folders.sorted().compactMap { folder in
            let file = dir.appendingPathComponent(folder).appendingPathComponent("SKILL.md")
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            let lines = text.components(separatedBy: "\n")
            guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
            var name = folder, about = ""
            for line in lines.dropFirst() {
                let l = line.trimmingCharacters(in: .whitespaces)
                if l == "---" { break }
                if l.hasPrefix("name:") { name = String(l.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
                if l.hasPrefix("description:") { about = String(l.dropFirst(12)).trimmingCharacters(in: .whitespaces) }
            }
            return SkillInfo(name: name, description: about, scope: "builtin", trust: "builtin", off: false)
        }
    }()
}

struct DataLayout: Equatable {
    struct Table: Equatable, Identifiable { var name: String; var columns: [String]; var id: String { name } }
    struct Migration: Equatable, Identifiable { var name: String; var sql: String; var destructive: Bool; var id: String { name } }
    var tables: [Table] = []
    var migrations: [Migration] = []
}

/// Steps 4-9 on the phone. Every AI action goes through the build computer; the phone keeps the
/// money rules (cap first), the tokens, and the approvals.
extension AppModel {
    var bcReady: Bool { buildComputer.isReady }

    func project(_ slug: String) -> Project? { projects.projects.first { $0.slug == slug } }

    /// Opens the project on the build computer once per session.
    func ensureOpen(_ slug: String) async throws {
        guard !openedProjects.contains(slug), let p = project(slug) else { return }
        var open: [String: Any] = ["owner": repoOwner(p) ?? "", "repo": p.repo, "slug": slug]
        if let b = p.branch { open["branch"] = b }
        try await buildComputer.call("POST", "/projects/open", open)
        openedProjects.insert(slug)
        // The build computer keeps the real monthly ledger; take it if it is higher than what this phone recorded.
        if let r = try? await buildComputer.call("GET", "/usage"),
           let s = r["spentUsd"] as? Double { spentThisMonth = max(spentThisMonth, s) }
    }

    /// The common money and model fields every AI job carries (rule 7).
    func aiBody(_ slug: String, _ extra: [String: Any] = [:]) throws -> [String: Any] {
        var body: [String: Any] = ["slug": slug, "spentUsd": spentThisMonth, "timeZone": settings.timeZone,
                                   "askFirst": settings.runMode == .askFirst, "phoneTools": PhoneGroup.on.map(\.rawValue)]
        addBuilder(slug, to: &body)
        addModelChoices(slug, to: &body)
        for (k, v) in extra { body[k] = v }
        return body
    }

    /// Starts a job and remembers it so the chat shows its live lines.
    @discardableResult
    func startJob(_ slug: String, _ path: String, _ extra: [String: Any], say: String? = nil) async -> Bool {
        guard !demo else { if let say { addLocalMessage(say, to: slug) }; return false }
        if let say { addLocalMessage(say, to: slug) }
        guard await buildComputer.ensureReady(self) else { return false }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("POST", path, try aiBody(slug, extra))
            if let job = r["jobId"] as? String {
                let builds = ["/milestones/quick-build", "/milestones/play", "/milestones/retest", "/specs/next-step", "/specs/build-all"].contains(path) || path.hasSuffix("/publish")
                buildComputer.track(job, for: slug, building: builds)
            }
            lastJobs[slug] = PausedRun(path: path, extra: extra)
            if path == "/plan", say != nil { Task { await self.nameThings(slug, chat: self.chatKey(slug)) } }
            return true
        } catch { show(error); return false }
    }

    func afterJob(_ slug: String) async {
        await loadRoadmap(slug)
        for m in roadmap(for: slug).milestones where m.specSlug != nil { await loadSpec(slug, m.id) }
        for m in roadmap(for: slug).milestones { await loadQuickChecklist(slug, m.id) }
        await loadCanvas(slug)
    }

    // MARK: Step 4: roadmap with AI

    func planWithAI(_ slug: String, message: String) async {
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        await startJob(slug, "/plan", ["message": clean], say: clean)
    }

    /// Draws a changed card's picture again (only when asked; about two cents).
    func redrawPicture(_ slug: String, _ m: Milestone) async {
        guard !demo, await buildComputer.ensureReady(self) else { return }
        do {
            try await ensureOpen(slug)
            var body: [String: Any] = ["slug": slug, "id": m.id, "spentUsd": spentThisMonth, "timeZone": settings.timeZone]
            if let pic = pictureChoice { body["pictureModel"] = pic }
            _ = try await buildComputer.call("POST", "/milestones/redraw", body)
            await loadRoadmap(slug)
        } catch { show(error) }
    }

    // MARK: Publish (step 6): <login>.github.io/<slug>/

    func loadPublished(_ slug: String) async {
        guard !demo, let api, let owner = storageOwner,
              let f = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: "projects/\(slug)/published.json"),
              let o = (try? JSONSerialization.jsonObject(with: f.content)) as? [String: Any],
              let u = (o["url"] as? String).flatMap(URL.init(string:)) else { return }
        published[slug] = u
    }

    func publish(_ slug: String) async {
        guard !demo, let api, let login = user?.login else { return }
        let site = "\(login.lowercased()).github.io"
        do {
            // One that moved to another account answers here too, but only the one in this account is at this address.
            if try await api.repo(owner: login, name: site)?.owner.lowercased() != login.lowercased() {
                let r = try await api.createPublicRepo(name: site, description: "Apps made with Rocket")
                try? await api.addRepoToInstallations(repoId: r.id)
                try? await api.enablePages(owner: login, repo: site)
            }
        } catch { show(error); return }
        await prepareLiveDatabase(slug)
        if await startJob(slug, "/projects/\(slug)/publish", [:], say: "Publish this app to the web.") {
            published[slug] = URL(string: "https://\(site)/\(slug)/")
        }
    }

    /// Takes the app off <login>.github.io (its code stays in its own repo).
    func unpublish(_ slug: String) async {
        guard !demo else { published[slug] = nil; return }
        if await startJob(slug, "/projects/\(slug)/unpublish", [:], say: "Take this app off the web.") {
            published[slug] = nil
        }
    }

    /// Asks the AI for a SKILL.md drawn from this chat, waits for it, and returns it for review.
    func draftSkill(_ slug: String) async throws -> String {
        if demo { return "---\nname: score-tables\ndescription: Lay out league tables the way this chat settled on.\n---\n\n# Score tables\n" }
        guard await buildComputer.ensureReady(self) else { throw FriendlyError("Your build computer isn't connected yet.") }
        try await ensureOpen(slug)
        let history = (threads[chatKey(slug)] ?? []).compactMap { m -> [String: String]? in
            switch m.role {
            case .owner: return ["role": "user", "content": m.text]
            case .assistant: return ["role": "assistant", "content": m.text]
            default: return nil
            }
        }
        guard !history.isEmpty else { throw FriendlyError("This chat is empty, so there's nothing to make a skill from yet.", action: "OK") }
        let r = try await buildComputer.call("POST", "/skills/draft", try aiBody(slug, ["history": history]))
        guard let job = r["jobId"] as? String else { throw FriendlyError("Rocket couldn't start drafting.") }
        for _ in 0..<240 {
            try await Task.sleep(for: .seconds(1.5))
            let j = try await buildComputer.call("GET", "/jobs/\(job)")
            if j["status"] as? String == "failed" { throw FriendlyError(j["error"] as? String ?? "Drafting didn't work.") }
            if let md = j["skillMd"] as? String, j["status"] as? String == "done" { return md }
        }
        throw FriendlyError("Drafting took too long. Try again.")
    }

    func moreIdeas(_ slug: String) async {
        await startJob(slug, "/plan", ["moreIdeas": true], say: "More ideas, please.")
    }

    func playMilestone(_ slug: String, _ m: Milestone, mode: BuildMode, bugfix: Bool = false) async {
        await startJob(slug, "/milestones/play", ["id": m.id, "mode": mode == .guided ? "guided" : "quick", "bugfix": bugfix],
                       say: "Start “\(m.title)”.")
    }

    /// Undo this milestone: the build computer prepares it on a side branch; the owner approves (rule 25).
    func prepareMilestoneUndo(_ slug: String, _ m: Milestone) async -> (branch: String, explain: String)? {
        guard !demo, await buildComputer.ensureReady(self) else { return nil }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("POST", "/milestones/undo", ["slug": slug, "id": m.id])
            guard let b = r["branch"] as? String else { return nil }
            return (b, r["explain"] as? String ?? "Undo this milestone?")
        } catch { show(error); return nil }
    }

    func finishMilestoneUndo(_ slug: String, _ m: Milestone, branch: String, approve: Bool) async {
        do {
            _ = try await buildComputer.call("POST", "/milestones/undo/apply", ["slug": slug, "id": m.id, "branch": branch, "approve": approve])
            if approve { addLocalMessage("Undid “\(m.title)”. It's a new checkpoint you can restore past.", to: slug) }
            await loadRoadmap(slug)
        } catch { show(error) }
    }

    // MARK: Step 5: Guided specs

    func loadSpec(_ slug: String, _ milestoneId: String) async {
        guard !demo, bcReady else { return }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("GET", "/specs/\(slug)/\(milestoneId)")
            if let s = SpecInfo(json: r) { specs[milestoneId] = s }
        } catch {}
    }

    func loadQuickChecklist(_ slug: String, _ milestoneId: String) async {
        if demo { return }
        guard bcReady else { return }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("GET", "/milestones/\(slug)/\(milestoneId)/checklist")
            let tasks = ((r["tasks"] as? [[String: Any]]) ?? []).compactMap { t -> SpecInfo.Step? in
                guard let n = t["n"] as? Int, let title = t["title"] as? String else { return nil }
                return SpecInfo.Step(n: n, title: title, done: t["done"] as? Bool ?? false,
                                     changes: t["changes"] as? String ?? "", check: t["check"] as? String ?? "",
                                     notChecked: t["notChecked"] as? String)
            }
            if !tasks.isEmpty { quickLists[milestoneId] = tasks }
        } catch {}
    }

    func approveSpecPart(_ slug: String, _ milestoneId: String, part: String) async {
        if demo { specs[milestoneId]?.approved.insert(part); return }
        do {
            _ = try await buildComputer.call("POST", "/specs/approve", ["slug": slug, "milestoneId": milestoneId, "part": part])
            await loadSpec(slug, milestoneId)
            // The next part is written straight after an approval.
            if specs[milestoneId]?.allApproved == false {
                await startJob(slug, "/specs/write", ["milestoneId": milestoneId])
            }
        } catch { show(error) }
    }

    func reviseSpec(_ slug: String, _ milestoneId: String, feedback: String) async {
        await startJob(slug, "/specs/write", ["milestoneId": milestoneId, "feedback": feedback], say: feedback)
    }

    func nextStep(_ slug: String, _ milestoneId: String) async {
        await startJob(slug, "/specs/next-step", ["milestoneId": milestoneId, "autoRun": settings.runMode != .askFirst], say: "Next step.")
    }

    func buildAll(_ slug: String, _ milestoneId: String, limitUsd: Double) async {
        await startJob(slug, "/specs/build-all", ["milestoneId": milestoneId, "limitUsd": limitUsd, "autoRun": settings.runMode != .askFirst],
                       say: String(format: "Build all, up to $%.2f.", limitUsd))
    }

    // MARK: Live previews

    func startPreview(_ slug: String) async {
        guard !demo else { return }
        previewState[slug] = "Getting ready…"
        guard await buildComputer.ensureReady(self) else { previewState[slug] = "Couldn't get ready. See the chat, then try again."; return }
        previewState[slug] = "Starting your preview…"
        do {
            try await ensureOpen(slug)
            for _ in 0..<3 {
                do {
                    let r = try await buildComputer.call("POST", "/projects/\(slug)/preview")
                    // Rocket's computer on Fly.io may answer with a path on its own address.
                    if let s = r["url"] as? String, let u = URL(string: s, relativeTo: BuildComputer.machineURL)?.absoluteURL, u.scheme == "https" {
                        previewURLs[slug] = u; previewState[slug] = nil; return
                    }
                } catch let e as BuildComputer.NeedsNetwork {
                    // Rule 2: add exactly this preview's host to the build computer's internet rules, then ask again.
                    previewState[slug] = "Connecting the preview…"
                    try await buildComputer.allowPreviewHost(e.host)
                }
            }
            previewState[slug] = "The preview didn't start. Try again."
        } catch {
            previewState[slug] = (error as? FriendlyError)?.message ?? "The preview didn't start."
        }
    }

    // MARK: Step 7: Canvas

    func loadCanvas(_ slug: String) async {
        guard !demo, let repo = dataRepo else { return }
        if let c = try? await repo.canvas(slug) { canvases[slug] = c }
    }

    func updateCanvas(_ slug: String, _ message: String, after: (() async -> Void)? = nil, _ change: @escaping (inout RocketCore.Canvas) -> Void) {
        var c = canvases[slug] ?? RocketCore.Canvas()
        change(&c)
        canvases[slug] = c
        guard !demo, let repo = dataRepo else { return }
        Task {
            do { canvases[slug] = try await repo.updateCanvas(slug, message, change); await after?() } catch { show(error) }
        }
    }

    /// The chosen model writes a one-or-two-sentence summary of what was just added (skipped when the
    /// build computer isn't up: summaries are a nicety, never a reason to start it).
    /// `instead`: the stand-in title of a note nobody named, so the AI names it too (unless it was renamed meanwhile).
    func summarizeCanvas(_ slug: String, id: String, text: String? = nil, data: Data? = nil, instead: String? = nil) async {
        guard !demo, bcReady else { return }
        var body: [String: Any] = ["slug": slug, "id": id, "spentUsd": spentThisMonth, "timeZone": settings.timeZone]
        addBuilder(slug, to: &body)
        if let text { body["text"] = String(text.prefix(30_000)) }
        if let data, data.count < 3_000_000 { body["b64"] = data.base64EncodedString() }
        if instead != nil { body["name"] = true }
        let r = try? await buildComputer.call("POST", "/canvas/summarize", body)
        if r?["summary"] is String { await loadCanvas(slug) }
        if let instead, let name = r?["name"] as? String {
            updateCanvas(slug, "rocket: name canvas note") { c in
                if let i = c.items.firstIndex(where: { $0.id == id && $0.title == instead }) { c.items[i].title = name }
            }
        }
    }

    func addNote(_ slug: String, title: String, text: String) {
        let (x, y) = (canvases[slug] ?? RocketCore.Canvas()).nextSpot()
        let item = CanvasItem(kind: .note, title: title.isEmpty ? Naming.note : title, x: x, y: y, addedBy: .owner, text: text)
        updateCanvas(slug, "rocket: canvas note", after: { [weak self] in await self?.summarizeCanvas(slug, id: item.id, text: text, instead: title.isEmpty ? Naming.note : nil) }) { c in
            if !c.items.contains(where: { $0.id == item.id }) { c.items.append(item) }
        }
    }

    func addLink(_ slug: String, url: String) {
        let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: clean.hasPrefix("http") ? clean : "https://\(clean)"), u.host != nil else {
            problem = FriendlyError("That doesn't look like a web address.", action: "OK"); return
        }
        updateCanvas(slug, "rocket: canvas link") { c in
            let (x, y) = c.nextSpot()
            c.items.append(CanvasItem(kind: .link, title: u.host ?? clean, x: x, y: y, addedBy: .owner, url: u.absoluteString))
        }
    }

    /// Files go to the project's "canvas" release as assets, never into the code (rule 31).
    func addFile(_ slug: String, name: String, data: Data) async {
        if demo { updateCanvas(slug, "") { _ = $0.addFile(title: name, assetRef: "demo", size: data.count) }; return }
        guard let api, let p = project(slug), let owner = repoOwner(p) else { return }
        do {
            let rel = try await api.canvasRelease(owner: owner, repo: p.repo)
            let safe = name.replacingOccurrences(of: " ", with: "_")
            let asset = try await api.uploadAsset(release: rel, name: "\(UUID().uuidString.prefix(8))-\(safe)", data: data, contentType: "application/octet-stream")
            var added: CanvasItem?
            updateCanvas(slug, "rocket: canvas file \(name)", after: { [weak self] in
                if let id = self?.canvases[slug]?.items.first(where: { $0.assetRef == String(asset.id) })?.id ?? added?.id {
                    await self?.summarizeCanvas(slug, id: id, data: data)
                }
            }) { added = $0.addFile(title: name, assetRef: String(asset.id), size: data.count) }
        } catch { show(error) }
    }

    /// A small picture of a Canvas file (the picture itself, a PDF's first page, a video frame), cached.
    func canvasThumbnail(_ slug: String, _ item: CanvasItem) async -> UIImage? {
        guard let ref = item.assetRef else { return nil }
        if let hit = CanvasThumbs.cache.object(forKey: ref as NSString) { return hit }
        let img: UIImage?
        if demo { img = DemoData.canvasThumbnail(item) }
        else {
            guard let url = try? await canvasFileURL(slug, item) else { return nil }
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 480, height: 320), scale: 2, representationTypes: .thumbnail)
            img = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req).uiImage
        }
        if let img { CanvasThumbs.cache.setObject(img, forKey: ref as NSString) }
        return img
    }

    /// A Canvas file's bytes from the project's "canvas" release, saved to a temporary file to show or open.
    func canvasFileURL(_ slug: String, _ item: CanvasItem) async throws -> URL {
        guard let ref = item.assetRef else { throw FriendlyError("This card has no file.", action: "OK") }
        guard !demo, ref != "demo" else { throw FriendlyError("Demo cards have no real file.", action: "OK") }
        let dir = FileManager.default.temporaryDirectory.appending(path: "canvas-\(ref.replacingOccurrences(of: ":", with: "-"))", directoryHint: .isDirectory)
        let url = dir.appending(path: item.title.replacingOccurrences(of: "/", with: "-"))
        if FileManager.default.fileExists(atPath: url.path) { return url }
        // A Canvas file the AI added on Rocket's computer stays there (it never needed the phone to be open).
        if ref.hasPrefix("local:") {
            guard await buildComputer.ensureReady(self) else { throw FriendlyError("Rocket's computer isn't connected yet.", action: "Try again") }
            let got = try await buildComputer.download("/canvas/\(slug)/\(ref.dropFirst(6))", name: item.title)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: got, to: url)
            return url
        }
        guard let api, let p = project(slug), let owner = repoOwner(p) else { throw FriendlyError("Sign in to GitHub first.", action: "OK") }
        let data = try await api.downloadAsset(owner: owner, repo: p.repo, id: ref)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    func toggleRemember(_ slug: String, _ item: CanvasItem) {
        updateCanvas(slug, "rocket: canvas remember") { c in
            if let i = c.items.firstIndex(where: { $0.id == item.id }) { c.items[i].remember.toggle() }
        }
    }

    func renameCanvasItem(_ slug: String, _ item: CanvasItem, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, n != item.title else { return }
        updateCanvas(slug, "rocket: canvas rename") { c in
            if let i = c.items.firstIndex(where: { $0.id == item.id }) { c.items[i].title = n }
        }
    }

    /// A copy next to the original (a file's copy points at the same stored file).
    func duplicateCanvasItem(_ slug: String, _ item: CanvasItem) {
        var copy = item
        copy.id = UUID().uuidString.lowercased()
        copy.title = item.title + " copy"
        copy.x += 32; copy.y += 32
        updateCanvas(slug, "rocket: canvas duplicate") { $0.items.append(copy) }
    }

    func removeCanvasItem(_ slug: String, _ item: CanvasItem) {
        updateCanvas(slug, "rocket: canvas remove") { $0.items.removeAll { $0.id == item.id } }
        pendingUndo = PendingUndo(text: "Removed “\(item.title)”", undo: { [weak self] in
            self?.updateCanvas(slug, "rocket: canvas undo remove") { $0.items.append(item) }
            self?.pendingUndo = nil
        })
    }

    // MARK: Step 8: own it (ZIP export and import)

    func exportZip(_ slug: String) async -> URL? {
        guard await buildComputer.ensureReady(self) else { return nil }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("POST", "/projects/\(slug)/export")
            guard let b64 = r["b64"] as? String, let data = Data(base64Encoded: b64) else { throw FriendlyError("The ZIP didn't arrive.") }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent((project(slug)?.name ?? slug).replacingOccurrences(of: "/", with: "-") + ".zip")
            try data.write(to: url)
            return url
        } catch { show(error); return nil }
    }

    /// Import: make a fresh project, then the build computer unpacks and checks the ZIP or GitHub copy.
    func importProject(name: String, zip: Data?, githubURL: String?) async -> Project? {
        if !demo {
            guard await buildComputer.ensureReady(self) else {
                problem = FriendlyError("Rocket couldn't get ready to bring it in. Try again.", detail: buildComputer.failureDetail ?? "")
                return nil
            }
        }
        guard let p = await createProject(name: name, mode: .quick, firstMessage: nil) else { return nil }
        if demo { return p }
        do {
            try await ensureOpen(p.slug)
            var body: [String: Any] = ["owner": repoOwner(p) ?? "", "repo": p.repo, "slug": p.slug, "name": name]
            if let b = p.branch { body["branch"] = b }
            if let zip { body["zipB64"] = zip.base64EncodedString() }
            if let githubURL { body["githubUrl"] = githubURL }
            let r = try await buildComputer.call("POST", "/import", body)
            let files = r["files"] as? Int ?? 0
            let skipped = (r["skipped"] as? [Any])?.count ?? 0
            addLocalMessage("Imported \(files) files\(skipped > 0 ? " (\(skipped) skipped for safety)" : ""). Its own rules, hooks and workflows are switched off until you look at them.", to: p.slug)
            await loadRoadmap(p.slug)
            await loadCanvas(p.slug)
            return p
        } catch { show(error); return p }
    }

    // MARK: Step 9: skills

    func loadSkills(_ slug: String?) async {
        guard !demo, bcReady else { return }
        do {
            var body: [String: Any] = [:]
            if let slug { body["slug"] = slug }
            let r = try await buildComputer.call("POST", "/skills/list", body)
            let off = Set((r["off"] as? [String]) ?? [])
            skills = ((r["skills"] as? [[String: Any]]) ?? []).compactMap { s in
                guard let n = s["name"] as? String else { return nil }
                return SkillInfo(name: n, description: s["description"] as? String ?? "", scope: s["scope"] as? String ?? "builtin",
                                 trust: s["trust"] as? String ?? "builtin", off: off.contains(n))
            }
        } catch {}
    }

    func setSkill(_ slug: String, _ name: String, on: Bool) {
        if let i = skills.firstIndex(where: { $0.name == name }) { skills[i].off = !on }
        guard !demo, let repo = dataRepo else { return }
        Task {
            do { _ = try await repo.updateSwitches(slug) { s in
                var off = Set(s.skillsOff)
                if on { off.remove(name) } else { off.insert(name) }
                s.skillsOff = off.sorted()
            } } catch { show(error) }
        }
    }

    // MARK: Chat history from rocket-data

    /// Reads a chat (the one on screen unless `chat` names another) and adds what only this phone has.
    /// False when it couldn't be read, so nobody takes a missing reply for a run that never answered.
    @discardableResult
    func loadThread(_ slug: String, chat: String? = nil) async -> Bool {
        guard !demo, let repo = dataRepo else { return false }
        if let f = try? await repo.chats(slug) {
            // A deleted first chat stays gone on relaunch: withFirst must not re-list it.
            let gone = Set((try? await repo.deleted())?.chats ?? [])
            var list = f.withFirst(slug, deleted: gone)
            // The chat on screen can be so new that rocket-data doesn't list it yet: it stays in the list.
            if let open = activeChat[slug], !list.contains(where: { $0.id == open }), !gone.contains(open), !deletedChatIds.contains(open),
               threads[open]?.isEmpty == false {
                list.append(chatLists[slug]?.first { $0.id == open } ?? ChatThread(id: open, projectSlug: slug, title: Naming.newChat))
            }
            chatLists[slug] = list.keepingNames(of: chatLists[slug] ?? [])
            deletedChatIds.formUnion(gone)
        }
        let key = chat ?? chatKey(slug)
        // Rocket's computer has the chat as it is right now (GitHub only gets it when a run ends); GitHub otherwise.
        var saved = await threadFromComputer(key)
        if saved?.isEmpty != false { saved = (try? await repo.thread(key)) ?? saved }
        guard let lines = saved else { return false }
        if !lines.isEmpty {
            let local = threads[key] ?? []
            let hidden = Set(chats(slug).first { $0.id == key }?.hidden ?? [])
            // Keep messages typed on this phone that haven't reached rocket-data yet (by id, so a reply is never doubled).
            threads[key] = ChatMerge.merge(saved: lines, local: local, hidden: hidden)
        }
        return true
    }

    /// The chat as Rocket's computer has it, or nil when it can't be asked.
    private func threadFromComputer(_ key: String) async -> [ChatMessage]? {
        guard buildComputer.onSprite, buildComputer.isReady, let r = try? await buildComputer.call("GET", "/threads/\(key)"),
              let rows = r["messages"] as? [Any] else { return nil }
        return ChatLines.parse(rows: rows, threadId: key)
    }

    // MARK: Chats: switch, continue in a new chat, fork, go back to a message

    func openChat(_ slug: String, _ id: String) async {
        activeChat[slug] = id == slug ? nil : id
        await loadThread(slug)
    }

    private func chatHistory(_ key: String) -> [[String: String]] {
        (threads[key] ?? []).compactMap { m in
            switch m.role {
            case .owner: return ["role": "user", "content": m.text]
            case .assistant, .summary: return ["role": "assistant", "content": m.text]
            default: return nil
            }
        }
    }

    /// Sums this chat up and opens a fresh chat that starts from that summary.
    func continueInNewChat(_ slug: String) async -> Bool {
        guard !demo else { return false }
        guard await buildComputer.ensureReady(self) else { return false }
        let key = chatKey(slug)
        busy = true; defer { busy = false }
        do {
            try await ensureOpen(slug)
            var body: [String: Any] = ["slug": slug, "fromThread": key, "history": chatHistory(key),
                                       "spentUsd": spentThisMonth, "timeZone": settings.timeZone]
            addBuilder(slug, to: &body)
            let r = try await buildComputer.call("POST", "/chats/continue", body)
            guard let id = r["threadId"] as? String else { return false }
            let title = r["title"] as? String ?? "New chat"
            var old = threads[key] ?? []
            old.append(ChatMessage(threadId: key, parentId: old.last?.id, role: .system, provenance: .agent, text: "Continued in “\(title)”."))
            threads[key] = old
            let from = currentChat(slug)?.title ?? "First chat"
            threads[id] = [ChatMessage(threadId: id, parentId: nil, role: .summary, provenance: .agent,
                                       text: "Continued from “\(from)”.\n\n\(r["summary"] as? String ?? "")")]
            var list = chats(slug)
            if let i = list.firstIndex(where: { $0.id == key }) { list[i].continuedIn = id }
            list.append(ChatThread(id: id, projectSlug: slug, title: title, milestoneId: currentChat(slug)?.milestoneId,
                                   continuedFrom: key, branch: currentChat(slug)?.branch ?? "main", summary: r["summary"] as? String))
            chatLists[slug] = list
            activeChat[slug] = id
            return true
        } catch { show(error); return false }
    }

    /// A new chat with this chat's messages up to `message`, and its own copy of the app as it was then.
    func forkChat(_ slug: String, from message: ChatMessage) async {
        guard !demo, await buildComputer.ensureReady(self) else { return }
        let key = chatKey(slug)
        let all = threads[key] ?? []
        guard let end = all.firstIndex(where: { $0.id == message.id }) else { return }
        let copied = Array(all[...end]).filter { [.owner, .assistant, .summary].contains($0.role) }
        busy = true; defer { busy = false }
        do {
            try await ensureOpen(slug)
            let msgs: [[String: Any]] = copied.map { m in
                var d: [String: Any] = ["role": m.role.rawValue, "text": m.text]
                if let c = m.commitSha { d["commitSha"] = c }
                return d
            }
            let r = try await buildComputer.call("POST", "/chats/fork", ["slug": slug, "fromThread": key, "messages": msgs,
                                                                         "at": ISO8601DateFormatter().string(from: message.createdAt.addingTimeInterval(1))])
            guard let id = r["threadId"] as? String else { return }
            let title = r["title"] as? String ?? "Fork"
            let branch = r["branch"] as? String ?? "main"
            let from = currentChat(slug)?.title ?? "First chat"
            threads[id] = copied.map { var c = $0; c.threadId = id; return c } + [
                ChatMessage(threadId: id, parentId: copied.last?.id, role: .system, provenance: .agent,
                            text: "Forked from “\(from)”." + (branch == "main" ? " \(r["note"] as? String ?? "")" : " Changes made here stay in this fork."))]
            var list = chats(slug)
            list.append(ChatThread(id: id, projectSlug: slug, title: title, branch: branch, forkedFrom: key))
            chatLists[slug] = list
            activeChat[slug] = id
        } catch { show(error) }
    }

    /// Puts the app's files back as they were at that reply (a new checkpoint, so it can be undone the same way).
    func goBack(_ slug: String, to message: ChatMessage) async {
        guard !demo, let sha = message.commitSha else { return }
        guard await buildComputer.ensureReady(self) else { return }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("POST", "/projects/\(slug)/restore", ["sha": sha])
            let new = (r["sha"] as? String).map { String($0.prefix(7)) } ?? ""
            let key = chatKey(slug)
            var list = threads[key] ?? []
            list.append(ChatMessage(threadId: key, parentId: list.last?.id, role: .system, provenance: .agent,
                                    text: "Went back to the app as it was at checkpoint \(sha.prefix(7)). Saved as checkpoint \(new).", commitSha: r["sha"] as? String))
            threads[key] = list
            jobTick[slug, default: 0] += 1
        } catch { show(error) }
    }

    // MARK: Step 6: apps that remember things (Supabase)

    func loadDataLayout(_ slug: String) async {
        guard !demo, bcReady else { return }
        do {
            try await ensureOpen(slug)
            let r = try await buildComputer.call("GET", "/projects/\(slug)/data-layout")
            var l = DataLayout()
            l.tables = ((r["tables"] as? [[String: Any]]) ?? []).compactMap { t in
                guard let n = t["table"] as? String ?? t["name"] as? String else { return nil }
                return DataLayout.Table(name: n, columns: t["columns"] as? [String] ?? [])
            }
            l.migrations = ((r["migrations"] as? [[String: Any]]) ?? []).compactMap { m in
                guard let n = m["name"] as? String else { return nil }
                return DataLayout.Migration(name: n, sql: m["sql"] as? String ?? "", destructive: m["destructive"] as? Bool ?? false)
            }
            dataLayouts[slug] = l
        } catch {}
    }

    func connectSupabase(token: String) async {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        Keychain.set(t, for: .supabaseToken)
        await findSupabase()
    }

    func findSupabase() async {
        guard let t = Keychain.get(.supabaseToken) else { return }
        do { supabaseProject = try await SupabaseAPI(token: t).findRocketApps() } catch { show(error) }
        if supabaseProject != nil { await ensureKeepAlive(); await loadSupabaseHealth() }
    }

    // MARK: Keeping rocket-apps awake, and its free-plan meter

    /// Sets up the 6-hourly check-in in rocket-data once (or when its recipe changes). No steps for the owner.
    func ensureKeepAlive() async {
        guard !demo, let t = Keychain.get(.supabaseToken), let ref = supabaseProject?.id, let api, let owner = storageOwner else { return }
        let path = KeepAlive.workflowPath
        let existing = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: path)
        if let e = existing, String(decoding: e.content, as: UTF8.self).contains(KeepAlive.version), String(decoding: e.content, as: UTF8.self).contains(ref) { return }
        let sb = SupabaseAPI(token: t)
        do {
            _ = try await sb.query(ref: ref, KeepAlive.functionSQL)
            guard let key = try await sb.publishableKey(ref: ref) else { throw FriendlyError("Supabase didn't give Rocket the app key it needs for the check-in.") }
            _ = try await api.putFile(owner: owner, repo: RocketDataRepo.name, path: path, content: Data(KeepAlive.workflow(ref: ref, publishableKey: key).utf8),
                                  message: "rocket: keep rocket-apps awake", sha: existing?.sha)
        } catch let f as FriendlyError {
            keepAliveProblem = f.message + ((f.detail + f.message).lowercased().contains("workflow") ? " Rocket's GitHub App needs the Workflows permission for this." : "")
        } catch {
            keepAliveProblem = "Rocket couldn't set up the check-in that keeps rocket-apps awake. GitHub may need Rocket's app to have the Workflows permission. (\(error))"
        }
    }

    func loadSupabaseHealth() async {
        guard !demo, let t = Keychain.get(.supabaseToken), let ref = supabaseProject?.id else { return }
        let sb = SupabaseAPI(token: t)
        if let p = try? await sb.project(ref: ref) { supabaseProject = p }
        if supabaseProject?.status?.contains("PAUSED") != true, supabaseProject?.status != "INACTIVE" {
            supabaseUsage = try? await sb.usage(ref: ref)
        }
        if let api, let owner = storageOwner, let f = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: KeepAlive.statusPath) {
            keepAliveStatus = try? JSONCoding.decoder.decode(KeepAlive.Status.self, from: f.content)
        }
    }

    /// "Wake rocket-apps": Supabase keeps a paused free project restorable.
    func wakeSupabase() async {
        guard let t = Keychain.get(.supabaseToken), let ref = supabaseProject?.id else { return }
        do {
            try await SupabaseAPI(token: t).restore(ref: ref)
            supabaseProject?.status = "RESTORING"
        } catch { show(error) }
    }

    /// One shared Supabase project ("rocket-apps") holds every app, each in its own schema (rule 17).
    func createSupabaseProject() async {
        guard let t = Keychain.get(.supabaseToken) else { return }
        let api = SupabaseAPI(token: t)
        do {
            guard let org = try await api.organizations().first else { throw FriendlyError("Your Supabase account has no organization yet. Make one on supabase.com first.") }
            var bytes = [UInt8](repeating: 0, count: 24)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            let pw = Data(bytes).base64EncodedString()
            supabaseProject = try await api.createRocketApps(organizationId: org.id, dbPassword: pw)
        } catch { show(error); return }
        // The new project takes a minute or two to start; the check-in is set up on the next visit if this is too early.
        try? await Task.sleep(for: .seconds(90))
        await ensureKeepAlive()
    }

    /// The phone applies migrations itself, so the Supabase token never leaves it. Destructive ones need a yes first.
    func applyMigrations(_ slug: String, allowDestructive: Bool) async -> String {
        guard let t = Keychain.get(.supabaseToken), let ref = supabaseProject?.id, let repo = dataRepo else { return "Connect Supabase first." }
        let api = SupabaseAPI(token: t)
        let appId = AppDataSQL.appId(for: slug)
        do {
            var cfg = try await repo.appData(slug)
            if cfg.appId == nil {
                _ = try await api.query(ref: ref, AppDataSQL.setup(appId: appId))
                try await api.exposeSchemas(ref: ref, [AppDataSQL.schema(appId)])
                cfg = try await repo.updateAppData(slug) { $0.appId = appId; $0.schema = AppDataSQL.schema(appId) }
            }
            let pending = (dataLayouts[slug]?.migrations ?? []).filter { !cfg.applied.contains($0.name) }
            if pending.isEmpty { return "Everything is up to date." }
            if supabaseUsage == nil { await loadSupabaseHealth() }
            if supabaseUsage?.level == .block {
                return "rocket-apps is over 90% of its free 500 MB, so new database changes wait. Delete old data, or move rocket-apps to Supabase's paid plan."
            }
            if !allowDestructive, let bad = pending.first(where: \.destructive) {
                return "“\(bad.name)” deletes data. Approve it to apply."
            }
            for m in pending {
                _ = try await api.query(ref: ref, AppDataSQL.apply(appId: appId, name: m.name, sql: m.sql))
                cfg = try await repo.updateAppData(slug) { $0.applied.append(m.name) }
            }
            return "Applied \(pending.count) change\(pending.count == 1 ? "" : "s") to your app's data."
        } catch {
            return (error as? FriendlyError)?.message ?? "The database refused that change."
        }
    }

    /// At first Publish: create the Live schema, record a backup, then push pending migrations (rule 18).
    func prepareLiveDatabase(_ slug: String) async {
        guard let t = Keychain.get(.supabaseToken), let ref = supabaseProject?.id, let repo = dataRepo else { return }
        let appId = AppDataSQL.appId(for: slug)
        do {
            var cfg = try await repo.appData(slug)
            guard cfg.appId != nil else { return }
            let api = SupabaseAPI(token: t)
            if !cfg.liveCreated {
                _ = try await api.query(ref: ref, AppDataSQL.setup(appId: appId, live: true))
                try await api.exposeSchemas(ref: ref, [AppDataSQL.schema(appId), AppDataSQL.schema(appId, live: true)])
                cfg = try await repo.updateAppData(slug) { $0.liveCreated = true }
            }
            _ = try await api.query(ref: ref, "select 1 from \(AppDataSQL.schema(appId, live: true))._rocket_migrations limit 1;")
            try await backupLiveDatabase(appId: appId, ref: ref, token: t)
            cfg = try await repo.updateAppData(slug) { $0.lastLiveBackupAt = Date() }
            let pending = (dataLayouts[slug]?.migrations ?? []).filter { !cfg.liveApplied.contains($0.name) }
            for m in pending {
                _ = try await api.query(ref: ref, AppDataSQL.apply(appId: appId, name: m.name, sql: m.sql, live: true))
                cfg = try await repo.updateAppData(slug) { $0.liveApplied.append(m.name) }
            }
        } catch { show(error) }
    }

    /// Streams an encrypted `_live` dump to a time-limited release asset on rocket-data, then the caller applies migrations.
    func backupLiveDatabase(appId: String, ref: String, token: String) async throws {
        guard let owner = storageOwner, let gh = api else { throw FriendlyError("Sign in to GitHub first.") }
        let schema = AppDataSQL.schema(appId, live: true)
        let supabase = SupabaseAPI(token: token)
        let listed = try await supabase.query(ref: ref, try LiveBackup.tablesSQL(schema: schema))
        let tables = LiveBackup.parseTables(listed.body)
        var parts: [(name: String, rows: Data)] = []
        for name in tables {
            let rows = try await supabase.query(ref: ref, try LiveBackup.dumpSQL(schema: schema, table: name))
            parts.append((name, rows.body))
        }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(appId).json")
        FileManager.default.createFile(atPath: tmp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: tmp)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: tmp) }
        try LiveBackup.writeDump(schema: schema, at: Date(), tables: parts, to: handle)
        try handle.close()
        let packed = try Data(contentsOf: tmp)
        let sealed = try encryptBackup(packed, key: backupKey(account: "backup.live"))
        var rel = try await gh.liveBackupRelease(owner: owner, repo: RocketDataRepo.name, appId: appId)
        for a in rel.assets ?? [] {
            try? await gh.deleteAsset(owner: owner, repo: RocketDataRepo.name, id: a.id)
        }
        rel = try await gh.liveBackupRelease(owner: owner, repo: RocketDataRepo.name, appId: appId)
        _ = try await gh.uploadAsset(release: rel, name: LiveBackup.assetName(appId: appId, at: Date()), data: sealed, contentType: "application/octet-stream")
    }
}

enum CanvasThumbs { static let cache = NSCache<NSString, UIImage>() }
