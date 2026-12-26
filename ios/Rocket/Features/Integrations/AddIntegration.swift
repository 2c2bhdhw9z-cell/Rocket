import SwiftUI
import UniformTypeIdentifiers
import RocketCore

/// One connected tool or web service from an older Rocket: where it's used, and removing it.
struct IntegrationDetailSheet: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemove = false

    var body: some View {
        let item = model.integrations.items.first { $0.id == id }
        RKForm {
            if let item {
                RKFacts([("Address", item.host ?? ""), ("Key", item.hasKey ? "Locked away" : "None"), ("Tools", item.kind == .mcp ? "\(item.pins.count)" : nil)])
                if let d = item.docsUrl, let u = URL(string: d) {
                    RKGroup { Link(destination: u) { RKRow(icon: "page", title: "Open the docs", accessory: .external) }.buttonStyle(.plain) }
                }
                RKSection("Use it in") {
                    ForEach(model.projects.visible) { p in
                        Toggle(p.name, isOn: Binding(get: { item.projects.contains(p.slug) },
                                                     set: { on in Task { await model.setIntegration(id, project: p.slug, on: on) } }))
                    }
                }
                Button("Remove \(item.name)") { confirmRemove = true }.buttonStyle(SecondaryButtonStyle(tint: .bad))
            }
        }
        .pageHeader(item?.name ?? "Connector")
        .tkSheet()
        .alert("Remove \(item?.name ?? "it")?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { Task { await model.removeIntegration(id); dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your apps stop being able to use it.") }
    }
}

/// Add a skill from a GitHub link or from Files (a .zip of its folder or a SKILL.md). The build computer
/// reads it first and shows what it found; nothing is added until you approve that exact version.
struct AddSkillSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var source: SkillSource?
    @State private var review: SkillReview?
    @State private var busy = false
    @State private var problem: String?
    @State private var picking = false
    @State private var scope = "global"
    @State private var showSearch: Bool
    /// "Make a skill from this chat": the project whose open chat the AI drafts a SKILL.md from.
    var draftFrom: String?
    @State private var drafting = false

    init(demoReview: Bool = false, demoSearch: Bool = false, draftFrom: String? = nil) {
        self.draftFrom = draftFrom
        if let draftFrom { _scope = State(initialValue: draftFrom) }
        _showSearch = State(initialValue: demoSearch)
        if demoReview {
            _link = State(initialValue: "https://github.com/acme/skills/tree/main/pdf-reports")
            _review = State(initialValue: SkillReview(name: "pdf-reports", description: "Make printable PDF reports from app data.", hasScripts: true,
                                                      warnings: [], verdict: "works", reasons: [], pin: ""))
        }
    }

    var body: some View {
        NavigationStack {
            RKForm {
                if draftFrom != nil { drafted } else { find }
                if let r = review { found(r) }
                if let problem { QuietNote(text: problem).padding(.horizontal, 6) }
                if busy, review == nil { BusyLine("Reading the skill…").padding(.horizontal, 6) }
            }
            .pageHeader(draftFrom == nil ? "Add a skill" : "Skill from this chat",
                        action: review == nil && !busy ? nil : .init(title: "Add", enabled: review?.verdict != "cannot", busy: busy) { Task { await install() } })
            .background(Color.sheet)
            .task { await draft() }
            .navigationDestination(isPresented: $showSearch) {
                SkillSearchView(demo: model.demo) { h in await pick(h) }.background(Color.sheet)
            }
            .filePicker(isPresented: $picking, multiple: false) { picked in
                guard let f = picked.first else { return }
                Task { await read(Self.load(f)) }
            }
        }
        .tkSheet()
    }

    /// Written from this chat, shown before it's added.
    @ViewBuilder private var drafted: some View {
        if drafting { BusyLine("Drafting a skill from this chat…").padding(.horizontal, 6) }
        else if case .files(let f) = source, let md = f["SKILL.md"].flatMap({ String(data: $0, encoding: .utf8) }) {
            Text(md).tkFont(14, design: .monospaced).foregroundStyle(Color.soft).lineLimit(14).card()
        }
        RKFootnote("Rocket wrote this from what you settled on in the chat. It's checked like any other skill before it's added.")
    }

    /// Three ways to find one.
    @ViewBuilder private var find: some View {
        RKGroup {
            Button { showSearch = true } label: { RKRow(icon: "search", title: "Search skills.sh", subtitle: "The public skill directory") }
            RKDivider()
            Button { picking = true } label: { RKRow(icon: "folder", title: "Pick from Files", subtitle: "A .zip of the skill, or its SKILL.md") }
        }
        .buttonStyle(.plain)
        .disabled(busy)
        HStack(spacing: 8) {
            TextField("Or paste a github.com link", text: $link)
                .tkFont(17).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await read(.github(link)) } }
            if link.hasPrefix("https://github.com/") {
                Button("Read it") { Task { await read(.github(link)) } }.buttonStyle(PillButtonStyle(prominent: true)).disabled(busy)
            }
        }
        .fieldWell()
        if review == nil { RKFootnote("A skill teaches Rocket how to do something. Rocket reads it and shows you what's in it before anything is added.") }
    }

    @ViewBuilder private func found(_ r: SkillReview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(r.name).tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
            Text(r.description).tkFont(15.5).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            if r.hasScripts { QuietNote(text: "It has scripts. They only run on your build computer.", ic: "terminal", color: .soft) }
            if r.verdict == "cannot" { QuietNote(text: r.reasons.first ?? "Rocket can't use this skill.", ic: "stopped", color: .bad) }
            else if r.verdict == "partly" { ForEach(r.reasons, id: \.self) { QuietNote(text: $0) } }
            ForEach(r.warnings, id: \.self) { QuietNote(text: $0) }
        }
        .card()
        RKSection("Add it to") {
            RKChoices(options: [("global", "Every app")] + model.projects.visible.map { ($0.slug, $0.name) }, selection: $scope)
        }
    }

    /// A .zip of the skill folder, or the SKILL.md on its own (folders can't be picked in copy mode).
    private static func load(_ f: PickedFile) -> SkillSource {
        (f.name as NSString).pathExtension.lowercased() == "zip" ? .zip(f.data) : .files(["SKILL.md": f.data])
    }

    /// skills.sh only knows owner/repo and the skill's name: find its folder, then review it as usual.
    private func pick(_ h: SkillsDirectory.Hit) async {
        guard let api = model.api else { problem = "Sign in to GitHub first."; return }
        busy = true; problem = nil
        do {
            link = try await api.skillFolderLink(h)
            busy = false
            await read(.github(link))
        } catch let f as FriendlyError { busy = false; problem = f.message } catch { busy = false; problem = error.localizedDescription }
    }

    private func draft() async {
        guard let slug = draftFrom, source == nil, !drafting else { return }
        drafting = true; problem = nil
        do {
            let md = try await model.draftSkill(slug)
            drafting = false
            let s = SkillSource.files(["SKILL.md": Data(md.utf8)])
            source = s
            if model.demo {
                review = SkillReview(name: "score-tables", description: "Lay out league tables the way this chat settled on.", hasScripts: false,
                                     warnings: [], verdict: "works", reasons: [], pin: "")
            } else { await read(s) }
        } catch let f as FriendlyError { drafting = false; problem = f.message } catch { drafting = false; problem = error.localizedDescription }
    }

    private func read(_ s: SkillSource) async {
        busy = true; problem = nil; review = nil
        defer { busy = false }
        do { review = try await model.reviewSkill(s); source = s }
        catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }

    private func install() async {
        guard let review, let source else { return }
        busy = true; problem = nil
        defer { busy = false }
        do {
            try await model.installSkill(source, review: review, slug: scope == "global" ? nil : scope)
            dismiss()
        } catch let f as FriendlyError { problem = f.message } catch { problem = error.localizedDescription }
    }
}
