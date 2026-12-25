import SwiftUI
import RocketCore

/// The plan: every step from an idea to a finished app, how each is doing, and what Rocket wrote for the one it's on.
struct PlanTab: View {
    let project: Project
    @Binding var openMilestoneId: String?
    var show: (WorkspaceTab) -> Void
    @Environment(AppModel.self) private var model
    @State private var opened: String?
    @State private var editing: Milestone?
    @State private var adding = false
    @State private var idea = ""
    @State private var undoPlan: (step: Milestone, branch: String, explain: String)?
    @State private var showBuildAll = false
    @State private var limitText = "5"
    @State private var feedback = ""

    private var slug: String { project.slug }
    private var busy: Bool { model.buildComputer.runningJob[slug] != nil }

    var body: some View {
        let steps = model.roadmap(for: slug).ordered
        let current = steps.first { $0.id == openMilestoneId } ?? steps.first { $0.status == .inProgress }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    BigTitle("Plan")
                    if !steps.isEmpty {
                        Text("\(steps.filter { $0.status == .done }.count) of \(steps.count) done").tkFont(15).foregroundStyle(Color.soft).padding(.horizontal, 6)
                    }
                }
                if steps.isEmpty { firstPlan } else {
                    SegmentBar(parts: steps.map { $0.status == .done ? 1 : $0.status == .inProgress ? 0.5 : 0 }).padding(.horizontal, 6)
                    RKGroup {
                        ForEach(Array(steps.enumerated()), id: \.element.id) { i, m in
                            if i > 0 { RKDivider() }
                            row(m, steps)
                        }
                        RKDivider()
                        Button { adding = true } label: { RKRow(icon: "plus", title: "Add a step", accessory: .plain) }.buttonStyle(.plain)
                    }
                    .animation(.smooth, value: steps.map(\.id))
                    extras(steps)
                }
                if let current { written(current) }
                if let layout = model.dataLayouts[slug], !layout.tables.isEmpty || !layout.migrations.isEmpty { DataLayoutSection(slug: slug, layout: layout) }
            }
            .frame(maxWidth: 700).frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .task(id: current?.id) {
            if let id = current?.id {
                await model.loadSpec(slug, id)
                await model.loadQuickChecklist(slug, id)
            }
            await model.loadDataLayout(slug)
            if model.supabaseProject != nil { await model.loadSupabaseHealth() }
        }
        .onChange(of: model.jobTick[slug]) { _, _ in Task { await model.loadDataLayout(slug) } }
        .onAppear {
            opened = opened ?? openMilestoneId
            guard model.demo else { return }
            if LaunchOptions.screen == "roadmap-new" { adding = true }
            if LaunchOptions.screen == "roadmap-broken" { opened = steps.first { $0.brokenSinceDone }?.id }
            else if LaunchOptions.screen == "roadmap" { opened = current?.id }
        }
        .sheet(isPresented: $adding) {
            StepEditor(milestone: Milestone(position: (steps.last?.position ?? -1) + 1, title: "", description: ""), isNew: true) { new in
                model.updateRoadmap(slug, "rocket: add milestone") { $0.milestones.append(new) }
            }
        }
        .sheet(item: $editing) { m in StepEditor(milestone: m, isNew: false) { save($0) } }
        .confirmationDialog("Undo this step?", isPresented: Binding(get: { undoPlan != nil }, set: { if !$0 && undoPlan != nil { keepStep() } }), titleVisibility: .visible) {
            Button("Undo it", role: .destructive) {
                if let u = undoPlan { undoPlan = nil; Task { await model.finishMilestoneUndo(slug, u.step, branch: u.branch, approve: true) } }
            }
            Button("Keep it", role: .cancel) { keepStep() }
        } message: { Text(undoPlan?.explain ?? "") }
        .alert("Build every step", isPresented: $showBuildAll) {
            TextField("Limit in dollars", text: $limitText).keyboardType(.decimalPad)
            Button("Build") {
                if let v = Double(limitText.replacingOccurrences(of: ",", with: ".")), v > 0, let id = current?.id {
                    show(.chat)
                    Task { await model.buildAll(slug, id, limitUsd: v) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Rocket works through it on its own and pauses when this has cost this many dollars.") }
    }

    // MARK: No plan yet

    private var firstPlan: some View {
        let empty = idea.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            Text("What should it do?").tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
            Text("Rocket splits it into steps. You can change any of them.").tkFont(15).foregroundStyle(Color.soft).padding(.top, 4)
            TextField("A scoreboard for my five-a-side club", text: $idea, axis: .vertical)
                .tkFont(17).lineLimit(3...6).padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.raised))
                .padding(.top, 14)
            Button("Make the plan") {
                let t = idea
                idea = ""
                show(.chat)
                Task { await model.planWithAI(slug, message: t) }
            }
            .buttonStyle(AccentButtonStyle(enabled: !empty && !busy)).disabled(empty || busy).padding(.top, 14)
            Text(model.pictureCostLine).tkFont(14).foregroundStyle(Color.soft).padding(.top, 12).accessibilityIdentifier("pictureCost")
            Button { adding = true } label: { Text("Add a step yourself").frame(maxWidth: .infinity, minHeight: 48) }
                .buttonStyle(.plain).tkFont(16, weight: .medium).foregroundStyle(Color.soft).padding(.top, 2)
        }
        .padding(16).cardSurface()
    }

    // MARK: Steps

    private func row(_ m: Milestone, _ steps: [Milestone]) -> some View {
        let s = state(m, steps)
        let isOpen = opened == m.id
        return VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.25)) { opened = isOpen ? nil : m.id } } label: {
                HStack(spacing: 14) {
                    PulseRing(pulse: s.pulse, size: 19).frame(width: 24)
                    Text(m.title).tkFont(17).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(s.word).tkFont(15.5).foregroundStyle(s.pulse.color).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 54).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides what it does" : "Shows what it does")
            if isOpen { details(m).padding(.leading, 54).padding(.trailing, 16).padding(.bottom, 14).transition(.opacity) }
        }
        .contentShape(Rectangle())
        .contextMenu { menu(m) }
        .draggable(m.id) { Text(m.title).tkFont(16, weight: .semibold).padding(.horizontal, 18).frame(height: 50).background(Capsule().fill(Color.raised)) }
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, id != m.id else { return false }
            withAnimation(.smooth) { move(id, to: m.position) }
            return true
        }
    }

    /// Done, being built, waiting for you, next or later.
    private func state(_ m: Milestone, _ steps: [Milestone]) -> (pulse: Pulse, word: String) {
        switch m.status {
        case .done: return m.brokenSinceDone ? (.failed, "Broke later") : (.done, "Done")
        case .inProgress:
            if busy { return model.openQuestions(slug).isEmpty ? (.busy, "Building") : (.need, "Needs you") }
            if let spec = model.specs[m.id], let next = spec.nextToApprove, spec.text[next] != nil { return (.need, "Needs you") }
            return (.next, "Started")
        case .pending: return steps.first { $0.status == .pending }?.id == m.id ? (.next, "Next") : (.next, "Later")
        }
    }

    private func details(_ m: Milestone) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !m.description.isEmpty { Text(m.description).tkFont(15).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
            if m.brokenSinceDone { QuietNote(text: "A later change broke this. \(String((m.retestFailed ?? "").prefix(200)))", color: .bad) }
            if let pic = m.mockupPaths.first {
                MockupImage(project: project, path: pic).frame(maxWidth: 150, maxHeight: 300, alignment: .leading)
                if m.mockupStale {
                    Button { Task { await model.redrawPicture(slug, m) } } label: { QuietNote(text: "The picture is out of date. Draw it again", ic: "reload", color: .soft) }.buttonStyle(.plain)
                }
            }
            if m.status == .done && m.branch != "main" { Text("Done on \(m.branch)").tkFont(14).foregroundStyle(Color.faint) }
            HStack(spacing: 8) {
                if m.status == .done {
                    Button(m.brokenSinceDone ? "Fix it" : "Open its chat") { m.brokenSinceDone ? start(m, bugfix: true) : talk(m) }.buttonStyle(CompactCapsuleStyle(prominent: m.brokenSinceDone, height: 40))
                } else {
                    Button(m.status == .inProgress ? "Carry on" : "Build it") { start(m) }
                        .buttonStyle(CompactCapsuleStyle(prominent: true, height: 40)).disabled(busy)
                }
                Menu { menu(m) } label: {
                    Image(ic: "more").icon(22).foregroundStyle(Color.ink).frame(width: 40, height: 40).background(Circle().fill(Color.raised)).contentShape(Circle())
                }
                .buttonStyle(.plain).accessibilityLabel("More for \(m.title)")
            }
        }
    }

    @ViewBuilder private func menu(_ m: Milestone) -> some View {
        Button { talk(m) } label: { Label("Talk about it", ic: "chat") }
        Button { editing = m } label: { Label("Edit", ic: "pencil") }
        if m.status == .done { Button { uncheck(m) } label: { Label("Not done yet", ic: "todo") } }
        else { Button { start(m, bugfix: true) } label: { Label("Fix a bug here", ic: "bug") } }
        if !m.commitShas.isEmpty {
            Button { Task { if let u = await model.prepareMilestoneUndo(slug, m) { undoPlan = (m, u.branch, u.explain) } } } label: { Label("Undo this step", ic: "undo") }
        }
        Button(role: .destructive) { remove(m) } label: { Label("Delete", ic: "trash") }
    }

    @ViewBuilder private func extras(_ steps: [Milestone]) -> some View {
        let done = steps.allSatisfy { $0.status == .done }
        let tested = steps.contains { $0.status == .done && $0.specSlug != nil }
        if done || tested {
            RKGroup {
                if done { Button { show(.chat); Task { await model.moreIdeas(slug) } } label: { RKRow(icon: "model", title: "More ideas", subtitle: "Every step is done. See what could come next", accessory: .plain) } }
                if done && tested { RKDivider() }
                if tested { Button { show(.chat); Task { await model.startJob(slug, "/milestones/retest", [:]) } } label: { RKRow(icon: "reload", title: "Check the finished steps again", accessory: .plain) } }
            }
            .buttonStyle(.plain).disabled(busy)
        }
    }

    // MARK: What Rocket wrote for this step

    @ViewBuilder private func written(_ m: Milestone) -> some View {
        if let spec = model.specs[m.id] {
            TKCaps(spec.kind == "bugfix" ? "Fixing \(m.title)" : m.title)
            RKGroup {
                ForEach(Array(SpecInfo.parts.enumerated()), id: \.element) { i, part in
                    if i > 0 { RKDivider() }
                    PartRow(spec: spec, part: part, busy: busy) { Task { await model.approveSpecPart(slug, m.id, part: part) } }
                }
            }
            if spec.allApproved {
                checklist(spec.tasks)
                if spec.remaining > 0 {
                    HStack(spacing: 10) {
                        Button("Next one") { show(.chat); Task { await model.nextStep(slug, m.id) } }.buttonStyle(AccentButtonStyle(enabled: !busy))
                        Button("Build them all") { showBuildAll = true }.buttonStyle(SecondaryButtonStyle())
                    }
                    .disabled(busy)
                }
            } else if spec.nextToApprove.flatMap({ spec.text[$0] }) != nil {
                RKSection {
                    TextField("What should be different?", text: $feedback, axis: .vertical).lineLimit(1...4)
                    Button("Ask for the change") {
                        let f = feedback
                        feedback = ""
                        show(.chat)
                        Task { await model.reviseSpec(slug, m.id, feedback: f) }
                    }
                    .disabled(feedback.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
        } else if let list = model.quickLists[m.id], !list.isEmpty {
            TKCaps(m.title)
            checklist(list)
            if list.contains(where: { !$0.done }) {
                Button("Start building") { show(.chat); Task { await model.buildQuickChecklist(slug, m.id) } }.buttonStyle(AccentButtonStyle(enabled: !busy)).disabled(busy)
            }
        }
    }

    @ViewBuilder private func checklist(_ list: [SpecInfo.Step]) -> some View {
        RKGroup {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                if i > 0 { RKDivider() }
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    PulseRing(pulse: t.done ? (t.notChecked == nil ? .done : .need) : .next, size: 19).frame(width: 24).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).tkFont(17).foregroundStyle(Color.ink)
                        if !t.changes.isEmpty { Text(t.changes).tkFont(14.5).foregroundStyle(Color.soft) }
                        if !t.check.isEmpty { Text("Checked by: \(t.check)").tkFont(14.5).foregroundStyle(Color.faint) }
                        if let why = t.notChecked { Text("Not checked: \(why)").tkFont(14.5).foregroundStyle(Color.need) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        if list.allSatisfy(\.done), list.contains(where: { $0.notChecked != nil }) {
            QuietNote(text: "It's all built, but some checks couldn't run on Rocket's computer. Try it yourself, then mark the step done.").padding(.horizontal, 8)
        }
    }

    // MARK: Actions

    /// Sets the step going and opens its chat. One builds at a time.
    private func start(_ m: Milestone, bugfix: Bool = false) {
        let other = model.roadmap(for: slug).milestones.first { $0.status == .inProgress && $0.id != m.id }
        if bugfix {
            Task { await model.playMilestone(slug, m, mode: .guided, bugfix: true) }
        } else {
            model.updateRoadmap(slug, "rocket: start milestone") { r in
                guard let i = r.milestones.firstIndex(where: { $0.id == m.id }) else { return }
                if other == nil { r.milestones[i].status = .inProgress }
                if r.milestones[i].threadId == nil { r.milestones[i].threadId = UUID().uuidString.lowercased() }
            }
            if other == nil, model.buildComputer.isReady {
                let mode = project.mode
                Task { await model.playMilestone(slug, m, mode: mode) }
            }
        }
        talk(m)
    }

    private func talk(_ m: Milestone) { openMilestoneId = m.id; show(.chat) }

    private func save(_ updated: Milestone) {
        model.updateRoadmap(slug, "rocket: edit milestone") { r in
            guard let i = r.milestones.firstIndex(where: { $0.id == updated.id }) else { return }
            var u = updated
            if u.status == .done && r.milestones[i].status != .done { u.doneBy = .owner }
            if u.description != r.milestones[i].description && !u.mockupPaths.isEmpty { u.mockupStale = true }
            u.updatedAt = Date()
            r.milestones[i] = u
        }
    }

    private func keepStep() {
        guard let u = undoPlan else { return }
        undoPlan = nil
        Task { await model.finishMilestoneUndo(slug, u.step, branch: u.branch, approve: false) }
    }

    /// Back to not started; the code isn't touched.
    private func uncheck(_ m: Milestone) {
        model.updateRoadmap(slug, "rocket: uncheck milestone") { r in
            if let i = r.milestones.firstIndex(where: { $0.id == m.id }) { r.milestones[i].status = .pending; r.milestones[i].doneBy = nil }
        }
        offerUndo("“\(m.title)” isn't done anymore") { r in
            if let i = r.milestones.firstIndex(where: { $0.id == m.id }) { r.milestones[i] = m }
        }
    }

    private func remove(_ m: Milestone) {
        model.updateRoadmap(slug, "rocket: delete milestone") { $0.milestones.removeAll { $0.id == m.id } }
        offerUndo("“\(m.title)” deleted") { r in
            if !r.milestones.contains(where: { $0.id == m.id }) { r.milestones.append(m) }
        }
    }

    private func offerUndo(_ text: String, _ back: @escaping (inout Roadmap) -> Void) {
        let slug = slug, model = model
        withAnimation { model.pendingUndo = PendingUndo(text: text) {
            model.updateRoadmap(slug, "rocket: undo", back)
            model.pendingUndo = nil
        } }
    }

    private func move(_ id: String, to position: Int) {
        model.updateRoadmap(slug, "rocket: reorder milestones") { r in
            var list = r.ordered
            guard let from = list.firstIndex(where: { $0.id == id }), let to = list.firstIndex(where: { $0.position == position }) else { return }
            let item = list.remove(at: from)
            list.insert(item, at: to)
            for (i, var m) in list.enumerated() { m.position = i; list[i] = m }
            r.milestones = list
        }
    }
}

/// One part of a careful plan (what it does, how it looks, the checklist): read it, then say yes.
private struct PartRow: View {
    var spec: SpecInfo
    var part: String
    var busy: Bool
    var approve: () -> Void
    @State private var open = false

    var body: some View {
        let text = spec.text[part]
        let approved = spec.approved.contains(part)
        let next = spec.nextToApprove == part
        let waiting = next && text != nil
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.25)) { open.toggle() } } label: {
                HStack(spacing: 14) {
                    PulseRing(pulse: approved ? .done : waiting ? .need : next && busy ? .busy : .next, size: 19).frame(width: 24)
                    Text(SpecInfo.title(part)).tkFont(17).foregroundStyle(Color.ink)
                    Spacer(minLength: 8)
                    Text(approved ? "Approved" : waiting ? "Read it" : next && busy ? "Writing" : "Later").tkFont(15.5)
                        .foregroundStyle(approved ? Color.good : waiting ? Color.need : Color.soft)
                }
                .padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(text == nil)
            if let text, open || waiting {
                VStack(alignment: .leading, spacing: 14) {
                    Text(LocalizedStringKey(text)).tkFont(15).foregroundStyle(Color.soft).lineLimit(open ? nil : 5).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if waiting {
                        HStack(spacing: 8) {
                            Button("Looks right", action: approve).buttonStyle(CompactCapsuleStyle(prominent: true, height: 40)).disabled(busy)
                            Button(open ? "Show less" : "Read it all") { withAnimation(.smooth) { open.toggle() } }.buttonStyle(CompactCapsuleStyle(prominent: false, height: 40))
                        }
                    }
                }
                .padding(.leading, 54).padding(.trailing, 16).padding(.bottom, 14)
            }
        }
    }
}

/// What the app stores, in plain words, and changes to it that are waiting.
struct DataLayoutSection: View {
    let slug: String
    let layout: DataLayout
    @Environment(AppModel.self) private var model
    @State private var result: String?
    @State private var confirmDestructive = false

    var body: some View {
        RKSection {
            ForEach(layout.tables) { t in
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.name.replacingOccurrences(of: "_", with: " ").capitalizedFirst)
                    Text(t.columns.joined(separator: ", ")).tkFont(14.5).foregroundStyle(Color.soft)
                }
            }
            if let u = model.supabaseUsage { SupabaseMeter(usage: u).padding(.vertical, 6) }
            if model.supabaseProject != nil, !layout.migrations.isEmpty {
                Button("Save \(layout.migrations.count) change\(layout.migrations.count == 1 ? "" : "s") to the database") {
                    Task { result = await model.applyMigrations(slug, allowDestructive: false); if result?.contains("deletes data") == true { confirmDestructive = true } }
                }
            }
        } header: { Text("What your app remembers") } footer: {
            if let result { Text(result) }
            else if model.supabaseProject == nil { Text("Connect Supabase in Settings so the app can keep things for real.") }
        }
        .confirmationDialog("This change deletes data", isPresented: $confirmDestructive, titleVisibility: .visible) {
            Button("Do it anyway", role: .destructive) { Task { result = await model.applyMigrations(slug, allowDestructive: true) } }
            Button("Not now", role: .cancel) {}
        } message: { Text(result ?? "") }
    }
}
