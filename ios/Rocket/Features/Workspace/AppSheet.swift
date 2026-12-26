import SwiftUI
import RocketCore

/// Everything about one app, from its name at the top of the screen: its chats, putting it on the web, its code, history
/// and rules, and what to do with it.
struct AppSheet: View {
    let project: Project
    var goToChat: () -> Void
    /// Watch sites put new steps in the plan.
    var planned: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    enum Page: String, Identifiable { case code, history, problems, rules, skills, helpers, watch, newSkill; var id: String { rawValue } }
    @State private var page: Page? = AppSheet.demoPage
    @State private var memory = ["workspace-context", "workspace-context-detail"].contains(LaunchOptions.screen ?? "")
    @State private var exported: ExportedZip?
    @State private var exporting = false
    @State private var confirmPublish = false
    @State private var confirmUnpublish = false
    @State private var confirmDelete = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var renamingChat: ChatThread?
    @State private var chatName = ""

    private static var demoPage: Page? {
        switch LaunchOptions.screen {
        case "workspace-files", "workspace-file-edit": return .code
        case "workspace-history": return .history
        case "workspace-problems": return .problems
        case "workspace-rules": return .rules
        case "workspace-project-skills": return .skills
        case "workspace-helpers": return .helpers
        case "workspace-watch": return .watch
        case "workspace-skill-draft": return .newSkill
        default: return nil
        }
    }

    var body: some View {
        let slug = project.slug
        NavigationStack {
            RKForm {
                chats
                web
                RKSection {
                    Toggle("Plan each step first", isOn: Binding(get: { project.mode == .guided }, set: { model.setMode(project, $0 ? .guided : .quick) }))
                    Toggle("Ask before big changes", isOn: Binding(get: { model.settings.runMode == .askFirst }, set: { on in
                        Task { await model.updateSettings("rocket: \(on ? RunMode.askFirst.title : RunMode.autoRun.title)") { $0.runMode = on ? .askFirst : .autoRun } }
                    }))
                    .accessibilityIdentifier("runMode")
                } footer: {
                    Text("Deleting data and paying always ask, in every app.")
                }
                RKGroup {
                    open("Rules", "note", .rules); RKDivider()
                    open("Skills", "skill", .skills); RKDivider()
                    open("Checks", "shield", .helpers); RKDivider()
                    open("Watch sites", "eye", .watch)
                }
                RKGroup {
                    open("Code", "code", .code); RKDivider()
                    open("History", "history", .history); RKDivider()
                    open("Problems", "warn", .problems)
                }
                RKGroup {
                    Button { model.togglePin(project) } label: { RKRow(icon: project.pinned ? "unpin" : "pin", title: project.pinned ? "Unpin" : "Pin to the top", accessory: .plain) }
                    RKDivider()
                    Button { newName = project.name; renaming = true } label: { RKRow(icon: "pencil", title: "Rename", accessory: .plain) }
                    RKDivider()
                    Button {
                        exporting = true
                        Task {
                            if let u = await model.exportZip(slug) { exported = ExportedZip(url: u) }
                            exporting = false
                        }
                    } label: { RKRow(icon: "zip", title: "Download as ZIP", value: exporting ? "Packing…" : nil, accessory: .plain) }
                    .disabled(exporting)
                    if let owner = model.repoOwner(project), let u = URL(string: "https://github.com/\(owner)/\(project.repo)\(project.branch.map { "/tree/\($0)" } ?? "")") {
                        RKDivider()
                        Link(destination: u) { RKRow(icon: "branch", title: "Open on GitHub", accessory: .external) }
                    }
                    RKDivider()
                    Button { confirmDelete = true; Task { await model.loadPublished(slug) } } label: { RKRow(icon: "trash", title: "Delete app", titleColor: .bad, accessory: .plain) }
                }
            }
            .buttonStyle(.plain)
            .pageHeader(project.name)
            .navigationDestination(isPresented: $memory) { ChatMemoryPage(slug: slug) }
            .tkSheet()
        }
        .tkSheet()
        .sheet(item: $page) { p in
            switch p {
            case .code: CodeSheet(project: project)
            case .history: HistorySheet(slug: slug)
            case .problems: ProblemsSheet(slug: slug)
            case .rules: RulesSheet(slug: slug)
            case .skills: ProjectSkillsSheet(slug: slug, fromChat: { page = nil; Task { try? await Task.sleep(for: .seconds(0.4)); page = .newSkill } })
            case .helpers: HelpersSheet(slug: slug)
            case .watch: WatchSitesSheet(project: project, onPlanned: { page = nil; dismiss(); planned() })
            case .newSkill: AddSkillSheet(draftFrom: slug)
            }
        }
        .shortSheet(item: $exported) { z in ExportSheet(zip: z) }
        .alert("Put it on the web?", isPresented: $confirmPublish) {
            Button("Publish") { dismiss(); goToChat(); Task { await model.publish(slug) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rocket builds the app and puts it at \((model.user?.login.lowercased() ?? "you")).github.io/\(slug). The published app's files are public on GitHub, and your other published apps share that address.")
        }
        .alert("Take this app off the web?", isPresented: $confirmUnpublish) {
            Button("Take it off", role: .destructive) { dismiss(); goToChat(); Task { await model.unpublish(slug) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its web address stops working. The app itself stays in your GitHub, and you can publish it again any time.")
        }
        .alert("Delete “\(project.name)”?", isPresented: $confirmDelete) {
            Button("Delete app", role: .destructive) { dismiss(); model.delete(project) }
            Button("Cancel", role: .cancel) {}
        } message: { Text(DeleteWords.message(project, published: model.published[slug] != nil)) }
        .alert("Rename app", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { model.rename(project, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename chat", isPresented: Binding(get: { renamingChat != nil }, set: { if !$0 { renamingChat = nil } })) {
            TextField("Name", text: $chatName)
            Button("Save") { if let c = renamingChat { model.renameChat(slug, c.id, to: chatName) }; renamingChat = nil }
            Button("Cancel", role: .cancel) { renamingChat = nil }
        }
    }

    // MARK: Chats

    private var chats: some View {
        let slug = project.slug
        return RKGroup {
            ForEach(model.chats(slug)) { c in
                Button { dismiss(); goToChat(); Task { await model.openChat(slug, c.id) } } label: {
                    RKRow(icon: c.isFork ? "branch" : "chat", title: c.title, accessory: c.id == model.chatKey(slug) ? .check : .plain)
                }
                .contextMenu {
                    Button { chatName = c.title; renamingChat = c } label: { Label("Rename", ic: "pencil") }
                    Button(role: .destructive) { model.deleteChat(slug, c.id) } label: { Label("Delete", ic: "trash") }
                }
                .accessibilityHint("Hold to rename or delete")
                RKDivider()
            }
            if !model.demo {
                Button { dismiss(); goToChat(); Task { await model.continueInNewChat(slug) } } label: {
                    RKRow(icon: "plus", title: "Continue in a new chat", accessory: .plain)
                }
                RKDivider()
            }
            Button { memory = true } label: {
                RKRow(icon: "thought", title: "Chat memory", value: "\(model.contextPercent(slug))% full",
                      valueColor: model.contextFraction(slug) >= ChatContext.warnAt ? .need : nil)
            }
            .accessibilityIdentifier("contextMeter")
        }
    }

    // MARK: On the web

    @ViewBuilder private var web: some View {
        let link = model.published[project.slug]
        RKGroup {
            if let link {
                Link(destination: link) {
                    RKRow(icon: "globe", title: "Open it on the web", subtitle: link.absoluteString.replacingOccurrences(of: "https://", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/")), accessory: .external)
                }
                RKDivider()
                ShareLink(item: link) { RKRow(icon: "share", title: "Share the link", accessory: .plain) }
                RKDivider()
            }
            Button { confirmPublish = true } label: { RKRow(icon: "publish", title: link == nil ? "Publish to the web" : "Publish again", accessory: .plain) }
            if link != nil {
                RKDivider()
                Button { confirmUnpublish = true } label: { RKRow(icon: "eyeoff", title: "Take it off the web", accessory: .plain) }
            }
        }
    }

    private func open(_ title: String, _ icon: String, _ p: Page) -> some View {
        Button { page = p } label: { RKRow(icon: icon, title: title) }
    }
}

/// How full the AI's memory of this chat is, what's in it, and making room.
struct ChatMemoryPage: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var parts: [ContextPart] {
        let fixed = model.contextParts[slug] ?? []
        let chat = max(0, model.contextUsed(slug).tokens - fixed.reduce(0) { $0 + $1.tokens })
        return ([ContextPart(id: "messages", tokens: chat)] + fixed).filter { $0.tokens > 0 }
    }

    /// The last reply's real split when there is one (instructions, rules and notes, chat, work, tool list), else an estimate.
    private var groups: [ContextPart] {
        if let real = model.contextBreakdown(slug) {
            return real.filter { $0.tokens > 0 }.map { ContextPart(id: $0.label, tokens: $0.tokens) }
        }
        func sum(_ ids: [String]) -> Int { parts.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.tokens } }
        return [ContextPart(id: "Instructions", tokens: sum(["instructions", "rules", "notes", "remember", "database"])),
                ContextPart(id: "This chat", tokens: sum(["messages"])),
                ContextPart(id: "Canvas", tokens: sum(["canvas"])),
                ContextPart(id: "Tools", tokens: sum(["tools", "skills"]))].filter { $0.tokens > 0 }
    }

    var body: some View {
        let used = model.contextUsed(slug)
        let window = model.contextWindow
        let fraction = ChatContext.fraction(used: used.tokens, window: window)
        RKForm {
            VStack(spacing: 4) {
                Text("\(model.contextPercent(slug))%").tkFont(46, weight: .bold).kerning(-1.4).monospacedDigit().foregroundStyle(Color.ink)
                Text("\(ChatContext.short(used.tokens)) of \(ChatContext.short(window)) tokens").tkFont(17).foregroundStyle(Color.soft).monospacedDigit()
            }
            .frame(maxWidth: .infinity).padding(.top, 10)
            .accessibilityElement(children: .combine)
            FuelBar(fraction: fraction, tint: fraction >= ChatContext.warnAt ? .need : .ink).padding(.horizontal, 6)
            RKFootnote("Everything the AI reads with each message: its instructions, your rules, this chat and the work done in it. When it's nearly full, the older part is summed up by itself so the chat can go on.")
            if !groups.isEmpty {
                RKSection {
                    ForEach(groups) { g in LabeledContent(g.id, value: ChatContext.short(g.tokens)).monospacedDigit() }
                } footer: {
                    Text(used.measured ? "Counted by \(model.settings.builderModel.flatMap(model.flyProviderName) ?? "OneProvider") on the last reply." : "Estimated until the first reply comes back.")
                }
            }
            VStack(spacing: 10) {
                Button("Sum it up now") { Task { await model.compactChat(slug) } }
                    .buttonStyle(AccentButtonStyle(enabled: model.canCompact(slug)))
                    .disabled(!model.canCompact(slug))
                    .accessibilityIdentifier("compactButton")
                if !model.canCompact(slug) { RKFootnote("There has to be more than \(ChatContext.keepRecent) messages to sum up.") }
            }
            .padding(.top, 4)
        }
        .pageHeader("Chat memory", leading: .back)
        .tkSheet()
    }
}

struct ExportedZip: Identifiable { let url: URL; var id: String { url.path } }

/// The whole app as one ZIP, ready to save to Files or send anywhere.
struct ExportSheet: View {
    let zip: ExportedZip

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Your ZIP is ready")
            VStack(spacing: 20) {
                BadgeIcon(ic: "zip")
                Text("It holds all the code, the plan and the Canvas, so you can open it anywhere or bring it back into Rocket later.")
                    .tkFont(16).foregroundStyle(Color.soft).multilineTextAlignment(.center)
                ShareLink(item: zip.url) { Text("Save or share it") }.buttonStyle(AccentButtonStyle())
            }
            .padding(.horizontal, 22).padding(.vertical, 14)
        }
        .fitSheet(scrolls: false)
    }
}

/// What Rocket should always do in this app, sent word for word with every request.
struct RulesSheet: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var original = ""
    @State private var loading = true
    @State private var saving = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What Rocket should always do in this app, one per line. They go with every request, word for word.")
                .tkFont(15).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text).tkFont(17).focused($focused).scrollContentBackground(.hidden).padding(10)
                if text.isEmpty && !loading {
                    Text("For example: Big readable buttons.").tkFont(17).foregroundStyle(Color.faint).padding(.horizontal, 15).padding(.vertical, 18).allowsHitTesting(false)
                }
                if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.sheetCard))
            if text.count > 4000 { QuietNote(text: "Long rules make every request slower and cost more (\(text.count) characters).").padding(.horizontal, 6) }
            if let problem { QuietNote(text: problem).padding(.horizontal, 6) }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .pageHeader("Rules", action: .init(title: "Save", enabled: !loading && text != original && text.count <= 20_000, busy: saving) { Task { await save() } })
        .tkSheet()
        .task {
            do { text = try await model.loadRules(slug); original = text } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
            loading = false
        }
    }

    private func save() async {
        saving = true; problem = nil
        defer { saving = false }
        do { try await model.saveRules(slug, text); dismiss() }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}

/// Which skills this app uses. Built-in ones ship with Rocket; yours are kept in your storage.
struct ProjectSkillsSheet: View {
    let slug: String
    var fromChat: (() -> Void)? = nil
    @Environment(AppModel.self) private var model

    var body: some View {
        RKForm {
            if model.skills.isEmpty {
                RKFootnote(model.buildComputer.isReady ? "Loading skills…" : "Skills show up after your first message.")
            }
            if let fromChat {
                RKGroup { Button(action: fromChat) { RKRow(icon: "skill", title: "Make a skill from this chat", subtitle: "Keep how something was done here, and use it anywhere") }.buttonStyle(.plain) }
            }
            ForEach(["builtin", "global", "project"], id: \.self) { scope in
                let list = model.skills.filter { $0.scope == scope }
                if !list.isEmpty {
                    RKSection(scope == "builtin" ? "Built in" : scope == "global" ? "Yours, in every app" : "This app only") {
                        ForEach(list) { s in
                            Toggle(isOn: Binding(get: { !(model.skills.first { $0.name == s.name }?.off ?? false) }, set: { model.setSkill(slug, s.name, on: $0) })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).tkFont(17)
                                    Text(s.description).tkFont(14.5).foregroundStyle(Color.soft).lineLimit(3)
                                }
                            }
                        }
                    }
                }
            }
            RKFootnote("Type / in the message box to use one for a single message. The AI never uses the ones that are off here.")
        }
        .pageHeader("Skills")
        .tkSheet()
        .task { await model.loadSkills(slug) }
    }
}
