import SwiftUI
import RocketCore

/// The context meter, Compact, and taking messages back (Edit, Regenerate, Try again).
extension AppModel {
    /// What's on screen in a project's chat (and what goes with the next message).
    func visibleThread(_ slug: String) -> [ChatMessage] {
        let key = chatKey(slug)
        return ChatContext.visible(threads[key] ?? [], chat: chats(slug).first { $0.id == key })
    }

    func recordContext(_ key: String, slug: String, tokens: Int) {
        let count = ChatContext.visible(threads[key] ?? [], chat: chats(slug).first { $0.id == key }).count
        contextMeasured[key] = [tokens, count]
        UserDefaults.standard.set(contextMeasured, forKey: "contextMeasured")
    }

    /// The selected model's whole context window (OneProvider's list, else its catalog).
    var contextWindow: Int { ChatContext.window(model: settings.builderModel, listed: buildComputer.models) }

    /// Tokens the next message carries and whether that's the API's count (true) or an estimate.
    func contextUsed(_ slug: String) -> (tokens: Int, measured: Bool) {
        if demo, ["workspace-context", "workspace-context-detail", "workspace-chat-tools"].contains(LaunchOptions.screen ?? "") { return (Int(Double(contextWindow) * 0.87), true) }
        let m = contextMeasured[chatKey(slug)]
        let fixed = contextParts[slug].map { $0.reduce(0) { $0 + $1.tokens } } ?? 6_000
        return ChatContext.used(measured: m?.first, measuredCount: m?.last ?? 0, visible: visibleThread(slug), fixedParts: fixed)
    }

    /// What the context is made of: the last reply's real count split the way the build computer measured it.
    /// Instructions are what's left of the count (Rocket's own and the AI service's), so the parts add up to it.
    func contextBreakdown(_ slug: String) -> [ContextPart]? {
        guard let split = contextSplits[chatKey(slug)], let measured = contextMeasured[chatKey(slug)]?.first, measured > 0 else { return nil }
        let used = contextUsed(slug).tokens
        let since = max(0, used - measured)
        var chat = split["chat"] ?? 0, work = split["work"] ?? 0, tools = split["tools"] ?? 0, rules = split["rules"] ?? 0
        let known = chat + work + tools + rules
        if known > measured {
            let k = Double(measured) / Double(known)
            chat = Int(Double(chat) * k); work = Int(Double(work) * k); tools = Int(Double(tools) * k); rules = Int(Double(rules) * k)
        }
        let instructions = max(0, measured - chat - work - tools - rules)
        return [ContextPart(id: "instructions", tokens: instructions), ContextPart(id: "rules", tokens: rules),
                ContextPart(id: "messages", tokens: chat + since), ContextPart(id: "work", tokens: work), ContextPart(id: "tools", tokens: tools)]
    }

    func contextFraction(_ slug: String) -> Double {
        ChatContext.fraction(used: contextUsed(slug).tokens, window: contextWindow)
    }

    /// The one percentage every context meter shows (composer ring, usage menu row, Context Window panel).
    func contextPercent(_ slug: String) -> Int {
        Int((contextFraction(slug) * 100).rounded())
    }

    func canCompact(_ slug: String) -> Bool { ChatContext.compactable(visibleThread(slug)) != nil }

    /// Sums up everything but the latest messages in place; the chat goes on with the summary instead.
    func compactChat(_ slug: String) async {
        let key = chatKey(slug)
        guard let part = ChatContext.compactable(visibleThread(slug)) else { return }
        if demo {
            setChat(slug, key) { $0.compactSummary = "Goals: a five-a-side score app. Decided: green buttons, a scoreboard first."; $0.compactedThrough = part.throughId }
            return
        }
        guard await buildComputer.ensureReady(self) else { return }
        busy = true; defer { busy = false }
        do {
            try await ensureOpen(slug)
            let history: [[String: String]] = part.older.map { m in
                m.role == .owner ? ["role": "user", "content": m.text] : ["role": "assistant", "content": m.text]
            }
            var body: [String: Any] = ["slug": slug, "threadId": key, "throughId": part.throughId, "history": history,
                                       "spentUsd": spentThisMonth, "timeZone": settings.timeZone]
            addBuilder(slug, to: &body)
            let r = try await buildComputer.call("POST", "/chats/compact", body)
            guard let summary = r["summary"] as? String else { return }
            setChat(slug, key) { $0.compactSummary = summary; $0.compactedThrough = part.throughId }
            if let c = r["costUsd"] as? Double { spent(c) }
            contextMeasured[key] = nil
            UserDefaults.standard.set(contextMeasured, forKey: "contextMeasured")
            // Compacting sums up the chat and its work: the next reply measures again.
            contextSplits[key] = nil
            UserDefaults.standard.set(contextSplits, forKey: "contextSplits")
        } catch { show(error) }
    }

    /// Takes messages out of the chat (kept in rocket-data's log, listed as hidden for this chat).
    func hideMessages(_ slug: String, _ ids: [String]) async {
        let key = chatKey(slug)
        setChat(slug, key) { $0.hidden = Array(Set(($0.hidden ?? []) + ids)) }
        contextMeasured[key] = nil
        guard !demo, buildComputer.isReady else { return }
        let real = ids.filter { !$0.hasPrefix("compact-") && !$0.hasPrefix("demo") }
        guard !real.isEmpty else { return }
        _ = try? await buildComputer.call("POST", "/chats/hide", ["slug": slug, "threadId": key, "ids": real])
    }

    /// The owner message a reply answers.
    func question(before reply: ChatMessage, in slug: String) -> ChatMessage? {
        let v = visibleThread(slug)
        guard let i = v.firstIndex(where: { $0.id == reply.id }) else { return nil }
        return v[..<i].last { $0.role == .owner }
    }

    /// Regenerate / Try again: the reply (and the question it answered) go, the question is asked again.
    func regenerate(_ slug: String, reply: ChatMessage) async {
        guard let q = question(before: reply, in: slug) else { return }
        let v = visibleThread(slug)
        guard let qi = v.firstIndex(where: { $0.id == q.id }) else { return }
        await hideMessages(slug, v[qi...].map(\.id))
        failedReplies.remove(reply.id)
        await sendChat(Self.asked(q.text), slug: slug, milestoneId: currentChat(slug)?.milestoneId)
    }

    /// Edit: this message and everything after it go; the edited text is sent in its place.
    func editAndResend(_ slug: String, message: ChatMessage, text: String) async {
        let v = visibleThread(slug)
        guard let i = v.firstIndex(where: { $0.id == message.id }) else { return }
        await hideMessages(slug, v[i...].map(\.id))
        await sendChat(text, slug: slug, milestoneId: currentChat(slug)?.milestoneId)
    }

    /// The text the owner typed, without the "📎 file" lines the chat adds.
    static func asked(_ shown: String) -> String {
        shown.components(separatedBy: "\n").filter { !$0.hasPrefix("📎 ") }.joined(separator: "\n")
    }

    func setPlanMode(_ on: Bool, for slug: String) {
        planMode[slug] = on
        UserDefaults.standard.set(planMode, forKey: "planMode")
    }

    /// A reply with Plan first on that really holds a plan to build (not an answer, a question or a "can't do that").
    func isPlan(_ m: ChatMessage) -> Bool { planReplies.contains(m.id) && PlanReply.hasPlan(m.text, steps: m.steps ?? []) }

    /// Build this plan: build the plan in the latest reply (this one turn changes files even with Plan Mode on).
    func implementPlan(_ slug: String) async {
        await sendChat("Implement the plan above.", slug: slug, milestoneId: currentChat(slug)?.milestoneId, planOnly: false)
    }

    /// Steering: the message goes into the running job at its next step, without stopping it.
    func steer(_ slug: String, text: String) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let key = chatKey(slug)
        let mine = addLocalMessage("Steering: \(clean)", to: slug)
        guard !demo else { return }
        guard let job = buildComputer.runningJob[slug] else {
            await hideMessages(slug, [mine.id])
            await sendChat(clean, slug: slug, milestoneId: currentChat(slug)?.milestoneId)
            return
        }
        do {
            _ = try await buildComputer.call("POST", "/jobs/\(job)/steer", ["text": clean, "threadId": key, "messageId": mine.id])
        } catch {
            // The run ended just then: send it as an ordinary message instead.
            await hideMessages(slug, [mine.id])
            await sendChat(clean, slug: slug, milestoneId: currentChat(slug)?.milestoneId)
        }
    }

    /// Queue: runs as a new message once the current job finishes.
    func queueChat(_ slug: String, text: String, images: [Data] = [], files: [PickedFile] = []) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty || !images.isEmpty || !files.isEmpty else { return }
        queuedChats[slug, default: []].append(QueuedChat(text: clean, images: images, files: files))
    }

    /// Stop & send: stops the job; the message goes first once it has stopped.
    func stopAndSend(_ slug: String, text: String, images: [Data] = [], files: [PickedFile] = []) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty || !images.isEmpty || !files.isEmpty else { return }
        queuedChats[slug, default: []].insert(QueuedChat(text: clean, images: images, files: files), at: 0)
        await stopChat(slug: slug)
    }

    func unqueue(_ slug: String, _ id: UUID) { queuedChats[slug]?.removeAll { $0.id == id } }

    private func setChat(_ slug: String, _ key: String, _ change: (inout ChatThread) -> Void) {
        // Never re-create a deleted chat from a stale context update.
        guard !deletedChatIds.contains(key) else { return }
        var list = chats(slug)
        if let i = list.firstIndex(where: { $0.id == key }) { change(&list[i]) }
        else { var c = ChatThread(id: key, projectSlug: slug, title: key == slug ? "First chat" : "Chat"); change(&c); list.append(c) }
        chatLists[slug] = list
    }
}

/// A message waiting for the running job (Queue, Stop & send).
struct QueuedChat: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var images: [Data] = []
    var files: [PickedFile] = []
}
