import Foundation
import RocketCore

/// Names for apps and chats. The AI writes them on Rocket's computer from what was asked; the phone saves them, and
/// only over Rocket's own stand-ins, never over a name the owner typed (rules in RocketCore's Naming.swift).
/// An app's slug never changes: its code branch, chats and web address hang on it.
extension AppModel {
    /// What the AI called an app and its chat. `idea`: the owner has said what to make, so the names can stay.
    struct Named: Sendable { var app: String?; var chat: String?; var idea: Bool; var costUsd: Double }

    // MARK: A new app

    /// Home's Send: makes the app for this request under a real name. The AI gets a few seconds to name it first
    /// (then its web address is right too); when that takes longer, the name follows by itself.
    func startApp(from request: String, files: [String] = []) async -> Project? {
        let text = files.isEmpty ? request : request + "\n(Attached: \(files.joined(separator: ", ")))"
        if demo { return await createProject(name: Naming.standIn(for: request), mode: .quick, nameSource: .draft, firstMessage: request) }
        let asking = buildComputer.isReady ? Task { await self.askForNames([["role": "user", "content": SecretScrubber.scrub(text)]], slug: nil) } : nil
        var named: Named?
        if let asking { named = await Self.value(of: asking, within: 5) }
        let name = named?.app ?? Naming.standIn(for: request)
        guard let p = await createProject(name: name, mode: .quick, nameSource: named?.app != nil && named?.idea == true ? .ai : .draft, firstMessage: nil) else { return nil }
        // The app was made with its name already, so this only names the chat.
        if let named { use(named, slug: p.slug, chat: p.slug, asked: 1) }
        else if let asking {
            namingNow.insert(p.slug)
            Task {
                let late = await asking.value
                namingNow.remove(p.slug)
                if let late { use(late, slug: p.slug, chat: p.slug, asked: 1) }
            }
        }
        return p
    }

    /// The task's answer, or nil when it takes longer than this (the task carries on).
    private static func value<T: Sendable>(of task: Task<T?, Never>, within seconds: Double) async -> T? {
        let (stream, answer) = AsyncStream<T?>.makeStream()
        Task { answer.yield(await task.value); answer.finish() }
        let clock = Task { try? await Task.sleep(for: .seconds(seconds)); answer.yield(nil); answer.finish() }
        defer { clock.cancel() }
        for await v in stream { return v }
        return nil
    }

    // MARK: Asking the AI

    /// Nil when the AI can't be asked or didn't come up with anything: names never show an error.
    private func askForNames(_ messages: [[String: String]], slug: String?) async -> Named? {
        var body: [String: Any] = ["messages": messages, "spentUsd": spentThisMonth, "timeZone": settings.timeZone,
                                   "taken": projects.visible.filter { $0.slug != slug && !$0.needsName }.map(\.name)]
        if let slug, let p = project(slug), !p.needsName { body["app"] = p.name }
        addBuilder(slug, to: &body)
        guard let r = try? await buildComputer.call("POST", "/names", body) else { return nil }
        let n = Named(app: r["app"] as? String, chat: r["chat"] as? String, idea: r["idea"] as? Bool ?? false, costUsd: r["costUsd"] as? Double ?? 0)
        spent(n.costUsd)
        return n
    }

    /// Names the app and this chat if they still have stand-ins. Called with each message, so an app that began with
    /// a question gets its name once the owner says what to make.
    func nameThings(_ slug: String, chat key: String) async {
        saveNamesAgain()
        guard !demo, buildComputer.isReady, let p = project(slug), !namingNow.contains(key),
              p.needsName || chats(slug).first(where: { $0.id == key })?.needsName == true else { return }
        let messages = Naming.messages(threads[key] ?? [])
        let asked = messages.filter { $0.role == .owner }.count
        let before = namesAsked[key] ?? 0
        guard asked > before, before == 0 || asked <= Naming.patience else { return }
        namingNow.insert(key)
        defer { namingNow.remove(key) }
        let sent = messages.map { ["role": $0.role == .owner ? "user" : "assistant", "content": SecretScrubber.scrub($0.text)] }
        guard let n = await askForNames(sent, slug: slug) else { return }
        use(n, slug: slug, chat: key, asked: asked)
    }

    /// Apps named by the first words of their first message (up to build 208), and any still waiting for a name.
    /// Runs when Rocket's computer connects. Only the name changes.
    func nameOldApps() async {
        guard !demo else { return }
        saveNamesAgain()
        for p in projects.visible where p.needsName || (p.nameSource == nil && !namesChecked.contains(p.slug)) {
            if threads[p.slug]?.contains(where: { $0.role == .owner }) != true { await loadThread(p.slug, chat: p.slug) }
            guard let first = threads[p.slug]?.first(where: { $0.role == .owner }) else { continue }
            if p.nameSource == nil {
                guard Naming.isFirstWords(p.name, of: first.text) else { namesChecked.insert(p.slug); continue }
                if let i = projects.projects.firstIndex(where: { $0.slug == p.slug && $0.nameSource == nil && $0.name == p.name }) {
                    projects.projects[i].nameSource = NameSource.draft.rawValue
                }
            }
            await nameThings(p.slug, chat: p.slug)
            // The saved list replaces the one here, and the next app's mark is only here.
            await namesSaving["app " + p.slug]?.value
        }
    }

    // MARK: Saving

    private func use(_ n: Named, slug: String, chat key: String, asked: Int) {
        let first = (namesAsked[key] ?? 0) == 0
        namesAsked[key] = asked
        // Until it's clear what the app is, its first name stays rather than changing with every question.
        if let name = n.app, let p = project(slug), p.needsName, n.idea || (first && name != p.name) { giveName(slug, name, instead: p.name, settled: n.idea) }
        if let title = n.chat, let c = chats(slug).first(where: { $0.id == key }), c.needsName {
            giveTitle(slug, key, title, instead: c.title, settled: n.idea || asked >= 2)
        }
    }

    /// Names GitHub didn't take the last time: once more, with the next message or when Rocket's computer connects.
    private func saveNamesAgain() {
        let again = namesUnsaved.values
        namesUnsaved = [:]
        for save in again { save() }
    }

    /// One save at a time for each name. One that fails is kept for later, with what GitHub still calls it (`was`),
    /// so the next name isn't mistaken for one that would overwrite a rename.
    private func saving(_ key: String, _ id: String, was: String, _ save: @escaping @MainActor (String) async throws -> Void) {
        let before = namesSaving[key]
        namesSaving[key] = Task {
            await before?.value
            let was = namesBehind[key] ?? was
            do {
                try await save(was)
                namesBehind[key] = nil
                namesUnsaved[key] = nil
            } catch {
                namesAsked[id] = nil   // after a restart it's still unnamed on GitHub, and asked for again
                namesBehind[key] = was
                namesUnsaved[key] = { [weak self] in self?.saving(key, id, was: was, save) }
            }
        }
    }

    private func giveName(_ slug: String, _ name: String, instead was: String, settled: Bool) {
        guard let i = projects.projects.firstIndex(where: { $0.slug == slug }),
              projects.projects[i].takeName(name, instead: was, settled: settled) else { return }
        saveCache()
        buildComputer.live.rename(slug, to: name)
        guard let repo = dataRepo else { return }
        saving("app " + slug, slug, was: was) { [weak self] was in
            guard let self, self.project(slug) != nil else { return }
            // Checked again on the newest list: a rename from anywhere else wins.
            self.take(try await repo.updateProjects("rocket: name \(slug)") { idx in
                if let j = idx.projects.firstIndex(where: { $0.slug == slug }) { idx.projects[j].takeName(name, instead: was, settled: settled) }
            }, from: repo)
        }
    }

    private func giveTitle(_ slug: String, _ key: String, _ title: String, instead was: String, settled: Bool) {
        var list = chats(slug)
        guard !deletedChatIds.contains(key), let i = list.firstIndex(where: { $0.id == key }),
              list[i].takeName(title, instead: was, settled: settled) else { return }
        chatLists[slug] = list
        let mine = list[i]
        guard let repo = dataRepo else { return }
        saving("chat " + key, key, was: was) { [weak self] was in
            guard let self, self.project(slug) != nil, !self.deletedChatIds.contains(key) else { return }
            try await repo.updateChats(slug, "rocket: name chat \(key)") { f in
                if let j = f.chats.firstIndex(where: { $0.id == key }) { f.chats[j].takeName(title, instead: was, settled: settled) }
                else { f.chats.insert(mine, at: key == slug ? 0 : f.chats.endIndex) }
            }
        }
    }
}
