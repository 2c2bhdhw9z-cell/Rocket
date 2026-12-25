import SwiftUI
import RocketCore

/// The Plan tab (step 5): the open milestone's Guided spec, approved part by part, then built
/// step by step or all at once under a spending limit. Also shows the app's data layout (step 6).
struct PlanTab: View {
    let project: Project
    var openMilestoneId: String?
    @Binding var showRoadmap: Bool
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var feedback = ""
    @State private var showBuildAll = false
    @State private var limitText = "5"
    @State private var expandedPart: String?

    var body: some View {
        let roadmap = model.roadmap(for: project.slug)
        let m = roadmap.milestones.first(where: { $0.id == openMilestoneId }) ?? roadmap.milestones.first(where: { $0.status == .inProgress })
        let busy = model.buildComputer.runningJob[project.slug] != nil
        List {
            Section {
                Button { showRoadmap = true } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: "map", size: 38, tint: .primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Roadmap").font(.headline)
                            let done = roadmap.milestones.filter { $0.status == .done }.count
                            Text(roadmap.milestones.isEmpty ? "No milestones yet. Tap to plan with AI." : "\(done) of \(roadmap.milestones.count) milestones done")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !roadmap.milestones.isEmpty {
                            let f = Double(roadmap.milestones.filter { $0.status == .done }.count) / Double(roadmap.milestones.count)
                            Gauge(value: f) { EmptyView() }.gaugeStyle(.accessoryCircularCapacity).tint(appearance.accentColor).scaleEffect(0.6).frame(width: 36, height: 36)
                        }
                        Image(systemName: "chevron.up").foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 48)
                }
                .buttonStyle(.plain)
            }
            Section {
                RunModePicker()
            } footer: {
                Text(model.settings.runMode == .askFirst
                     ? "Ask First: Rocket asks before changing Rules or plans, deleting files or adding add-ons."
                     : "Auto-Run: Rocket works through on its own. Deleting data and paying still always ask.")
            }
            if let m {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(m.title).font(.headline)
                        Text(m.description).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: { Label("Open milestone", systemImage: "flag.fill").textCase(nil) }

                if let spec = model.specs[m.id] {
                    specSections(spec, m, busy: busy)
                } else if let list = model.quickLists[m.id], !list.isEmpty {
                    quickSection(list, m, busy: busy)
                } else {
                    Section {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "doc.text.magnifyingglass").font(.title2).foregroundStyle(appearance.accentText)
                            Text(project.mode == .guided
                                 ? "Tap ▶ on this milestone in the Roadmap. Rocket writes What It Does first, then How It Looks & Works, then the Build Checklist; you approve each one."
                                 : "Tap ▶ on this milestone in the Roadmap. Rocket writes a short checklist of 1 to 3 items, each with its test, then waits for you to start building.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } header: { Label("Plan", systemImage: "checklist").textCase(nil) }
                }
            } else {
                Section {
                    Text("Open a milestone from the Roadmap to see its plan and checklist here.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let layout = model.dataLayouts[project.slug], !layout.tables.isEmpty || !layout.migrations.isEmpty {
                DataLayoutSection(slug: project.slug, layout: layout)
            }
        }
        .scrollContentBackground(.hidden)
        .task(id: m?.id) {
            if let id = m?.id {
                await model.loadSpec(project.slug, id)
                await model.loadQuickChecklist(project.slug, id)
            }
            await model.loadDataLayout(project.slug)
            if model.supabaseProject != nil { await model.loadSupabaseHealth() }
        }
        .onChange(of: model.jobTick[project.slug]) { _, _ in Task { await model.loadDataLayout(project.slug) } }
        .alert("Build All", isPresented: $showBuildAll) {
            TextField("Limit in dollars", text: $limitText).keyboardType(.decimalPad)
            Button("Build all") {
                if let v = Double(limitText.replacingOccurrences(of: ",", with: ".")), v > 0, let id = m?.id {
                    Task { await model.buildAll(project.slug, id, limitUsd: v) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rocket works through every step on its own and pauses when this job has spent this much.")
        }
    }

    @ViewBuilder
    private func specSections(_ spec: SpecInfo, _ m: Milestone, busy: Bool) -> some View {
        Section {
            ForEach(SpecInfo.parts, id: \.self) { part in
                partRow(spec, m, part: part, busy: busy)
            }
        } header: {
            Label(spec.kind == "bugfix" ? "Bug fix plan" : "Plan", systemImage: "checklist").textCase(nil)
        } footer: {
            Text("Each part is approved in order. Approving one has Rocket write the next.")
        }
        if spec.allApproved {
            Section {
                ForEach(spec.tasks) { t in
                    taskRow(t)
                }
                if spec.remaining > 0 {
                    HStack(spacing: 10) {
                        Button { Task { await model.nextStep(project.slug, m.id) } } label: { Label("Next Step", systemImage: "forward.frame.fill") }
                            .buttonStyle(AccentButtonStyle(enabled: !busy)).disabled(busy)
                        Button { showBuildAll = true } label: { Label("Build All", systemImage: "forward.fill") }
                            .buttonStyle(SecondaryButtonStyle()).disabled(busy)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                } else {
                    finishedLabel(spec.tasks, "Every step passed its check.")
                }
            } header: {
                Label("Build Checklist · \(spec.tasks.count - spec.remaining) of \(spec.tasks.count) done", systemImage: "list.bullet.clipboard").textCase(nil)
            }
        } else {
            Section {
                TextField("What should change in this part?", text: $feedback, axis: .vertical).lineLimit(1...4)
                Button {
                    let f = feedback
                    feedback = ""
                    Task { await model.reviseSpec(project.slug, m.id, feedback: f) }
                } label: { Label("Ask for changes", systemImage: "arrow.triangle.2.circlepath") }
                .disabled(feedback.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            } header: { Label("Not quite right?", systemImage: "bubble.left.and.text.bubble.right").textCase(nil) }
        }
    }


    @ViewBuilder
    private func quickSection(_ list: [SpecInfo.Step], _ m: Milestone, busy: Bool) -> some View {
        Section {
            ForEach(list) { t in taskRow(t) }
            if list.contains(where: { !$0.done }) {
                Button { Task { await model.buildQuickChecklist(project.slug, m.id) } } label: {
                    Label("Start building", systemImage: "play.fill")
                }
                .buttonStyle(AccentButtonStyle(enabled: !busy)).disabled(busy)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            } else {
                finishedLabel(list, "Every item passed its check.")
            }
        } header: {
            Label("Quick Build checklist · \(list.filter(\.done).count) of \(list.count)", systemImage: "list.bullet.clipboard").textCase(nil)
        } footer: {
            Text("Each item has a test you can see. Rocket turns the card green only after every test passes.")
        }
    }

    /// All built: green only when every check really ran (an iPhone app can't be built on Rocket's Linux computer).
    @ViewBuilder
    private func finishedLabel(_ list: [SpecInfo.Step], _ passed: String) -> some View {
        if list.contains(where: { $0.notChecked != nil }) {
            Label("Everything is built, but some checks couldn't run here. Try it yourself, then mark the card done.", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
        } else {
            Label(passed, systemImage: "checkmark.seal.fill").foregroundStyle(.green)
        }
    }

    @ViewBuilder
    private func taskRow(_ t: SpecInfo.Step) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: t.done ? "checkmark.circle.fill" : "circle")
                .font(.title3).foregroundStyle(t.done ? (t.notChecked == nil ? Color.green : Color.orange) : Color.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(t.n). \(t.title)").font(.subheadline).strikethrough(t.done, color: .secondary)
                    .foregroundStyle(t.done ? .secondary : .primary)
                if !t.changes.isEmpty { Text(t.changes).font(.caption).foregroundStyle(.secondary) }
                if !t.check.isEmpty { Text("Test: \(t.check)").font(.caption.monospaced()).foregroundStyle(.secondary) }
                if let why = t.notChecked { Text("Not checked: \(why)").font(.caption).foregroundStyle(.orange) }
            }
        }
        .frame(minHeight: 36)
    }

    private func partRow(_ spec: SpecInfo, _ m: Milestone, part: String, busy: Bool) -> some View {
        let text = spec.text[part]
        let approved = spec.approved.contains(part)
        let isNext = spec.nextToApprove == part
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: approved ? "checkmark.circle.fill" : text == nil ? "circle.dotted" : "doc.text.fill")
                    .font(.title3)
                    .foregroundStyle(approved ? Color.green : text == nil ? Color.secondary : appearance.accentText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SpecInfo.title(part)).font(.subheadline.weight(.semibold))
                    Text(approved ? "Approved" : text == nil ? (isNext && busy ? "Writing…" : "Not written yet") : "Ready for you to read")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if text != nil {
                    Button { withAnimation(.snappy) { expandedPart = expandedPart == part ? nil : part } } label: {
                        Image(systemName: expandedPart == part ? "chevron.up" : "chevron.down")
                    }
                    .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel(expandedPart == part ? "Hide" : "Read")
                }
            }
            if let text, expandedPart == part {
                Text(LocalizedStringKey(text)).font(.footnote).textSelection(.enabled)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if isNext && text != nil && !approved {
                Button { Task { await model.approveSpecPart(project.slug, m.id, part: part) } } label: {
                    Label("Approve \(SpecInfo.title(part))", systemImage: "checkmark")
                }
                .buttonStyle(AccentButtonStyle(enabled: !busy)).disabled(busy)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Step 6: what the app stores, in plain words, and the pending database changes.
struct DataLayoutSection: View {
    let slug: String
    let layout: DataLayout
    @Environment(AppModel.self) private var model
    @State private var result: String?
    @State private var confirmDestructive = false

    var body: some View {
        Section {
            ForEach(layout.tables) { t in
                HStack(alignment: .top, spacing: 12) {
                    SettingsRow(t.name.replacingOccurrences(of: "_", with: " ").capitalized, "tablecells", .teal)
                    Spacer()
                    Text(t.columns.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                }
            }
            if let u = model.supabaseUsage { SupabaseMeter(usage: u).padding(.vertical, 4) }
            if model.supabaseProject != nil {
                Button { Task { result = await model.applyMigrations(slug, allowDestructive: false); if result?.contains("deletes data") == true { confirmDestructive = true } } } label: {
                    Label("Apply \(layout.migrations.count) database change\(layout.migrations.count == 1 ? "" : "s")", systemImage: "arrow.down.to.line.compact")
                }
            } else {
                Text("Connect Supabase in Settings so this app can remember things for real.").font(.footnote).foregroundStyle(.secondary)
            }
            if let result { Text(result).font(.footnote).foregroundStyle(.secondary) }
        } header: { Label("What your app remembers", systemImage: "cylinder.split.1x2.fill").textCase(nil) }
        .confirmationDialog("This change deletes data", isPresented: $confirmDestructive, titleVisibility: .visible) {
            Button("Apply anyway", role: .destructive) { Task { result = await model.applyMigrations(slug, allowDestructive: true) } }
            Button("Not now", role: .cancel) {}
        } message: { Text(result ?? "") }
    }
}
