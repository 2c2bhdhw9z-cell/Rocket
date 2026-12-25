import SwiftUI
import RocketCore

enum WorkspaceTab: String, CaseIterable, Identifiable {
    case chat = "Chat", files = "Files", plan = "Plan", canvas = "Canvas", preview = "Preview"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .chat: return "bubble.left.and.text.bubble.right"
        case .files: return "folder"
        case .plan: return "checklist"
        case .canvas: return "square.grid.2x2"
        case .preview: return "globe"
        }
    }
}

struct WorkspaceView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var tab: WorkspaceTab = .chat
    @State private var showRoadmap = false
    @State private var openMilestoneId: String?
    @State private var showSkills = false
    @State private var showRules = LaunchOptions.screen == "workspace-rules"
    @State private var showHelpers = LaunchOptions.screen == "workspace-helpers"
    @State private var showWatch = LaunchOptions.screen == "workspace-watch"
    /// Watched-page notes are written once per launch, the first time a project opens.
    private static var wroteNotes = false
    @State private var exported: ExportedZip?
    @State private var exporting = false
    @State private var confirmPublish = false
    @State private var confirmUnpublish = false
    @State private var skillFromChat = LaunchOptions.screen == "workspace-skill-draft"
    @State private var showHistory = LaunchOptions.screen == "workspace-history"
    @State private var showProblems = LaunchOptions.screen == "workspace-problems"
    @State private var showReady = LaunchOptions.screen == "workspace-ready"

    @Environment(\.dismiss) private var dismiss
    @Namespace private var ns

    /// A notification asked for this project on a tab (Open preview, Go back to last working).
    private func takeTabRequest() {
        guard let t = model.openTabRequest else { return }
        model.openTabRequest = nil
        tab = t
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            switch tab {
            case .preview: PreviewTab(project: project, onSent: { tab = .chat })
            case .chat:
                // Nothing floats over the messages: the live app is in the Preview tab.
                ChatTab(project: project, openMilestoneId: $openMilestoneId, showRoadmap: $showRoadmap)
            case .files: FilesTab(project: currentProject)
            case .plan: PlanTab(project: project, openMilestoneId: openMilestoneId, showRoadmap: $showRoadmap)
            case .canvas: CanvasTab(project: project, onAsked: { tab = .chat })
            }
        }
        .tkPage()
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { takeTabRequest() }
        .onChange(of: model.openTabRequest) { _, _ in takeTabRequest() }
        .sheet(isPresented: $showRoadmap) {
            RoadmapBoard(project: project) { milestone in
                openMilestoneId = milestone.id
                tab = .chat
                showRoadmap = false
            }
        }
        .sheet(isPresented: $showSkills) { ProjectSkillsSheet(slug: project.slug) }
        .sheet(isPresented: $showRules) { RulesSheet(slug: project.slug) }
        .sheet(isPresented: $showHelpers) { HelpersSheet(slug: project.slug) }
        .sheet(isPresented: $showWatch) { WatchSitesSheet(project: project, onPlanned: { showWatch = false; showRoadmap = true }) }
        .confirmationDialog("Publish to the web?", isPresented: $confirmPublish, titleVisibility: .visible) {
            Button("Publish") { tab = .chat; Task { await model.publish(project.slug) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rocket builds the app and puts it at \((model.user?.login.lowercased() ?? "you")).github.io/\(project.slug). The published app's files are public on GitHub, and your other published apps share that address.")
        }
        .sheet(item: $exported) { z in ExportSheet(zip: z) }
        .sheet(isPresented: $skillFromChat) { AddSkillSheet(draftFrom: project.slug) }
        .sheet(isPresented: $showHistory) { HistorySheet(slug: project.slug) }
        .sheet(isPresented: $showProblems) { ProblemsSheet(slug: project.slug) }
        .sheet(isPresented: $showReady) {
            ReadySheet(project: currentProject,
                       openPreview: { showReady = false; tab = .preview },
                       publish: { showReady = false; confirmPublish = true })
        }
        .onChange(of: model.buildComputer.runningJob[project.slug]) { old, new in
            // A run just ended well: show what's ready.
            guard old != nil, new == nil, tab == .chat else { return }
            let last = (model.threads[model.chatKey(project.slug)] ?? []).last { $0.role == .assistant }
            if let last, last.commitSha != nil, !model.failedReplies.contains(last.id), !model.notVersions.contains(last.id) { showReady = true }
        }
        .confirmationDialog("Take this app off the web?", isPresented: $confirmUnpublish, titleVisibility: .visible) {
            Button("Unpublish", role: .destructive) { tab = .chat; Task { await model.unpublish(project.slug) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its web address stops working. The app itself stays in your GitHub, and you can publish it again any time.")
        }
        .task {
            await model.loadRoadmap(project.slug)
            await model.loadPublished(project.slug)
            await model.runDailyHelpers(project.slug)
            if !Self.wroteNotes, model.bcReady { Self.wroteNotes = true; await model.writeIntelligenceNotes() }
            if model.demo {
                if LaunchOptions.screen?.hasPrefix("roadmap") == true { showRoadmap = true }
                if LaunchOptions.screen == "workspace-preview" || LaunchOptions.screen == "workspace-point" { tab = .preview }
                if LaunchOptions.screen == "workspace-plan" || LaunchOptions.screen == "workspace-quick-list" { tab = .plan }
                if LaunchOptions.screen == "workspace-canvas" || LaunchOptions.screen == "workspace-canvas-board" { tab = .canvas }
                if LaunchOptions.screen == "workspace-files" || LaunchOptions.screen == "workspace-file-edit" { tab = .files }
                if LaunchOptions.screen == "workspace-project-skills" { showSkills = true }
                if LaunchOptions.screen == "workspace-milestone" {
                    openMilestoneId = model.roadmap(for: project.slug).milestones.first { $0.status == .inProgress }?.id
                }
            }
        }
    }

    private var currentProject: Project { model.projects.projects.first { $0.slug == project.slug } ?? project }

    /// Back, the app (its thumbnail, name and status), the Roadmap and the project's menu; under them the
    /// project's views (Chat, Preview, Plan, Canvas, Files) as one glass strip, always in sight.
    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                GlassCircle(systemName: "chevron.left", size: 46, label: "Back") { dismiss() }
                HStack(spacing: 10) {
                    AppThumb(project: currentProject, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(currentProject.name).tkFont(15, weight: .semibold).foregroundStyle(Color.primary).lineLimit(1)
                        Text(statusLine).tkFont(12).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                }
                .padding(.leading, 6).padding(.trailing, 18)
                .frame(minHeight: 46)
                .rocketGlass(Capsule(), interactive: false)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                GlassCircle(systemName: "map", size: 46, label: "Roadmap") { showRoadmap = true }
                Menu { menuItems } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.primary)
                        .frame(width: 46, height: 46).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rocketGlass(Circle())
                .accessibilityLabel("Project menu")
            }
            tabStrip
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
        .overlay(alignment: .center) { if exporting { ProgressView() } }
    }

    /// The project's views: icons, with the name of the one you're on (like the reference apps' tab bars).
    private var tabStrip: some View {
        HStack(spacing: 2) {
            ForEach([WorkspaceTab.chat, .preview, .plan, .canvas, .files]) { w in
                let on = tab == w
                Button { withAnimation(.snappy) { tab = w } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: w.icon).font(.system(size: 14, weight: .semibold))
                        if on { Text(w.rawValue).tkFont(14, weight: .semibold).lineLimit(1).fixedSize() }
                    }
                    .foregroundStyle(on ? Color.primary : Color.secondary)
                    .padding(.horizontal, on ? 14 : 0)
                    .frame(maxWidth: on ? nil : CGFloat.infinity, minHeight: 38)
                    .background { if on { Capsule().fill(Color.primary.opacity(0.12)) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(w.rawValue)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .rocketGlass(Capsule(), interactive: false)
        .sensoryFeedback(.selection, trigger: tab)
    }

    private var versions: Int { (model.threads[project.slug] ?? []).filter { $0.commitSha != nil }.count }

    private var statusLine: String {
        if model.buildComputer.isBuilding(project.slug) { return "Building · version \(versions + 1)" }
        if tab != .chat { return tab.rawValue }
        if model.published[project.slug] != nil { return "Published" }
        return "Edited \(shortAgo(currentProject.updatedAt))"
    }

    @ViewBuilder private var menuItems: some View {
        Text(currentProject.name)
        Button { showRoadmap = true } label: { Label("Roadmap", systemImage: "map") }
        if !model.demo {
            Button { tab = .chat; Task { await model.continueInNewChat(project.slug) } } label: {
                Label("Continue in a new chat", systemImage: "arrow.right.circle")
            }
        }
        Picker("How Rocket works", selection: Binding(get: { currentProject.mode }, set: { model.setMode(currentProject, $0) })) {
            ForEach(BuildMode.allCases, id: \.self) { Text($0 == .quick ? "Just build it" : "Plan each step first").tag($0) }
        }
        Button { model.togglePin(currentProject) } label: {
            Label(currentProject.pinned ? "Unpin" : "Pin", systemImage: "pin")
        }
        Divider()
        Button { confirmPublish = true } label: { Label(model.published[project.slug] == nil ? "Publish to the web" : "Publish again", systemImage: "paperplane") }
        if let u = model.published[project.slug] {
            Link(destination: u) { Label("Open the published app", systemImage: "safari") }
            Button(role: .destructive) { confirmUnpublish = true } label: { Label("Unpublish", systemImage: "eye.slash") }
        }
        Button { showHistory = true } label: { Label("History", systemImage: "clock.arrow.circlepath") }
        Button { showProblems = true } label: { Label("Problems", systemImage: "exclamationmark.triangle") }
        Button { showRules = true } label: { Label("Rules", systemImage: "list.bullet.rectangle") }
        Button { showSkills = true } label: { Label("Skills", systemImage: "wand.and.stars") }
        Button { tab = .chat; skillFromChat = true } label: { Label("Make a skill from this chat", systemImage: "wand.and.rays") }
        Button { showHelpers = true } label: { Label("Helpers", systemImage: "checkmark.shield") }
        Button { showWatch = true } label: { Label("Watch sites", systemImage: "binoculars") }
        Button {
            exporting = true
            Task {
                if let u = await model.exportZip(project.slug) { exported = ExportedZip(url: u) }
                exporting = false
            }
        } label: { Label("Download as ZIP", systemImage: "arrow.down.doc") }
        if let owner = model.storageOwner, let u = URL(string: "https://github.com/\(owner)/\(currentProject.repo)\(currentProject.branch.map { "/tree/\($0)" } ?? "")") {
            Link(destination: u) { Label("Open on GitHub", systemImage: "arrow.up.right.square") }
        }
    }
}

/// Rules: what Rocket should always do in this project, sent word for word with every request.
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
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text("What Rocket should always do in this project, one per line. They go with every request, word for word.")
                    .tkFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text).focused($focused).scrollContentBackground(.hidden)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.06)))
                    if text.isEmpty && !loading {
                        Text("For example: Big readable buttons.").foregroundStyle(.tertiary).padding(.horizontal, 13).padding(.vertical, 16).allowsHitTesting(false)
                    }
                    if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
                if text.count > 4000 {
                    Text("Long Rules make every request slower and cost more (\(text.count) characters).").tkFont(12).foregroundStyle(.orange)
                }
                if let problem { Text(problem).tkFont(13).foregroundStyle(.orange) }
            }
            .padding(16)
            .navigationTitle("Rules")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Save") { Task { await save() } }.disabled(loading || text == original || text.count > 20_000)
                    }
                }
            }
            .task {
                do { text = try await model.loadRules(slug); original = text } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
                loading = false
            }
        }
    }

    private func save() async {
        saving = true; problem = nil
        defer { saving = false }
        do { try await model.saveRules(slug, text); dismiss() }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}

struct DotGrid: View {
    /// Where the board has been panned to and how far it's zoomed, so the dots move with it (an endless board).
    var offset: CGSize = .zero
    var scale: CGFloat = 1

    var body: some View {
        SwiftUI.Canvas { ctx, size in
            // Keep the dots readable when zoomed far out: double the spacing until they're at least 14 pt apart.
            var step: CGFloat = 22 * scale
            while step < 14 { step *= 2 }
            let dot: CGFloat = max(1.2, min(2.5, 2 * scale))
            let startX = offset.width.truncatingRemainder(dividingBy: step) - step
            let startY = offset.height.truncatingRemainder(dividingBy: step) - step
            var y = startY
            while y < size.height + step {
                var x = startX
                while x < size.width + step {
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: dot, height: dot)), with: .color(.secondary.opacity(0.25)))
                    x += step
                }
                y += step
            }
        }
    }
}

/// A calm empty state like the reference apps: three tilted tiles with the icon on the middle one,
/// a title and one line, no box around it.
struct EmptyStateCard: View {
    var icon: String
    var title: String
    var text: String
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        VStack(spacing: 12) {
            ZStack {
                tile(t, nil).rotationEffect(.degrees(-11)).offset(x: -54, y: 6)
                tile(t, nil).rotationEffect(.degrees(11)).offset(x: 54, y: 6)
                tile(t, icon)
            }
            .frame(height: 96)
            .padding(.bottom, 8)
            .accessibilityHidden(true)
            Text(title).tkFont(20, weight: .semibold).foregroundStyle(t.text).multilineTextAlignment(.center)
            Text(text).tkFont(15).foregroundStyle(t.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 340)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tile(_ t: TK, _ symbol: String?) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(symbol == nil ? t.text.opacity(t.dark ? 0.07 : 0.05) : t.raised)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.hairline, lineWidth: 0.5))
            .overlay {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 28, weight: .regular)).foregroundStyle(t.text)
                }
            }
            .frame(width: 76, height: 76)
            .shadow(color: .black.opacity(t.dark ? 0.4 : 0.08), radius: 12, y: 6)
    }
}

struct ExportedZip: Identifiable { let url: URL; var id: String { url.path } }

/// "Own it" (step 8): the whole project as one ZIP, ready to save to Files or send anywhere.
struct ExportSheet: View {
    let zip: ExportedZip
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            IconTile(systemName: "doc.zipper", size: 64)
            Text("Your ZIP is ready").font(.system(.title2, design: .rounded, weight: .bold))
            Text("It holds all the code plus the roadmap and Canvas list, so you can open it anywhere or bring it back into Rocket later.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            ShareLink(item: zip.url) { Label("Save or share \(zip.url.lastPathComponent)", systemImage: "square.and.arrow.up") }
                .buttonStyle(AccentButtonStyle())
            Button("Done") { dismiss() }.frame(minHeight: 44)
        }
        .padding(28)
        .presentationDetents([.medium])
    }
}

/// Step 9: which skills this project uses. Built-in ones ship with Rocket; yours live in rocket-data.
struct ProjectSkillsSheet: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if model.skills.isEmpty {
                    Section {
                        Text(model.buildComputer.isReady ? "Loading skills…" : "Skills show up after your first message.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                ForEach(["builtin", "global", "project"], id: \.self) { scope in
                    let title = scope == "builtin" ? "Built in" : scope == "global" ? "Yours, every project" : "This project only"
                    let list = model.skills.filter { $0.scope == scope }
                    if !list.isEmpty {
                        Section(title) {
                            ForEach(list) { s in
                                Toggle(isOn: Binding(get: { !(model.skills.first { $0.name == s.name }?.off ?? false) },
                                                     set: { model.setSkill(slug, s.name, on: $0) })) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("/\(s.name)").font(.subheadline.weight(.semibold).monospaced())
                                        Text(s.description).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }
                Section {
                    Text("Type / in the chat bar to use one for a single message. Switched-off skills are never offered to the AI in this project.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Skills")
            .tkOpaqueSheet()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await model.loadSkills(slug) }
        }
    }
}
