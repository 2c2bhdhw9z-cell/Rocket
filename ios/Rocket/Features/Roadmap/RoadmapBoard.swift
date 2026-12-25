import SwiftUI
import RocketCore

/// The Roadmap board (Part 3 Step 2, DESIGN): always dark, cards zig-zag down a dotted path.
struct RoadmapBoard: View {
    let project: Project
    var onPlay: (Milestone) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Milestone?
    @State private var adding = false
    @State private var undo: PendingUndo?
    @State private var expanded: Set<String> = []
    @State private var planText = ""
    @State private var undoPlan: (milestone: Milestone, branch: String, explain: String)?
    @State private var dragging: String?
    @State private var broken: Milestone?

    static let green = Color(RGB(hex: "#3CD25A")!)
    @ScaledMetric private var inset: CGFloat = 56

    var body: some View {
        let cards = model.roadmap(for: project.slug).ordered
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(spacing: 0) {
                        if model.buildComputer.runningJob[project.slug] != nil {
                            HStack(spacing: 10) {
                                ProgressView().tint(.white)
                                Text("Working on your roadmap…").tkFont(14, weight: .medium).foregroundStyle(.white.opacity(0.8))
                            }
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Capsule().fill(Self.cardFill))
                            .padding(.bottom, 18)
                        }
                        if cards.isEmpty { planCard }
                        ForEach(Array(cards.enumerated()), id: \.element.id) { i, m in
                            card(m, index: i)
                                .containerRelativeFrame(.horizontal) { w, _ in w * 0.80 }
                                .frame(maxWidth: .infinity, alignment: i.isMultiple(of: 2) ? .leading : .trailing)
                            if i < cards.count - 1 {
                                DottedConnector(fromLeft: i.isMultiple(of: 2), done: m.status == .done)
                                    .frame(height: 44)
                            }
                        }
                        Button { adding = true } label: {
                            Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 50, height: 50)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: Circle())
                        .padding(.top, 30)
                        .accessibilityLabel("Add a milestone")
                        if cards.contains(where: { $0.status == .done && $0.specSlug != nil }) {
                            Button { Task { await model.startJob(project.slug, "/milestones/retest", [:]) } } label: {
                                Label("Re-test finished milestones", systemImage: "arrow.clockwise.circle")
                                    .tkFont(14, weight: .medium)
                            }
                            .buttonStyle(.plain).foregroundStyle(.white.opacity(0.8))
                            .disabled(model.buildComputer.runningJob[project.slug] != nil)
                            .padding(.top, 18)
                        }
                        if !cards.isEmpty && cards.allSatisfy({ $0.status == .done }) {
                            Button { Task { await model.moreIdeas(project.slug) } } label: {
                                Label("More ideas", systemImage: "sparkles")
                            }
                            .buttonStyle(AccentPillStyle())
                            .disabled(model.buildComputer.runningJob[project.slug] != nil)
                            .padding(.top, 16)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 26)
                    .padding(.bottom, 120)
                    .animation(.snappy, value: cards.map(\.id))
                }
                .scrollIndicators(.hidden)
                if let undo {
                    UndoToast(text: undo.text, undo: undo.undo).environment(\.colorScheme, .dark).padding(.bottom, 20)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert(broken.map { "“\($0.title)” no longer passes" } ?? "", isPresented: Binding(get: { broken != nil }, set: { if !$0 { broken = nil } })) {
                Button("Open its chat") { if let m = broken { broken = nil; onPlay(m) } }
                Button("OK", role: .cancel) { broken = nil }
            } message: {
                Text(String((broken?.retestFailed ?? "").prefix(400)))
            }
            .sheet(item: $editing) { m in
                MilestoneEditor(milestone: m, isNew: false) { updated in
                    model.updateRoadmap(project.slug, "rocket: edit milestone") { r in
                        if let i = r.milestones.firstIndex(where: { $0.id == updated.id }) {
                            var u = updated
                            if u.status == .done && r.milestones[i].status != .done { u.doneBy = .owner }
                            if u.description != r.milestones[i].description && !u.mockupPaths.isEmpty { u.mockupStale = true }
                            u.updatedAt = Date()
                            r.milestones[i] = u
                        }
                    }
                }
            }
            .confirmationDialog("Undo this milestone?", isPresented: Binding(get: { undoPlan != nil }, set: { if !$0 && undoPlan != nil { cancelUndoPlan() } }), titleVisibility: .visible) {
                Button("Undo it", role: .destructive) {
                    if let u = undoPlan { undoPlan = nil; Task { await model.finishMilestoneUndo(project.slug, u.milestone, branch: u.branch, approve: true) } }
                }
                Button("Keep it", role: .cancel) { cancelUndoPlan() }
            } message: { Text(undoPlan?.explain ?? "") }
            .sheet(isPresented: $adding) {
                MilestoneEditor(milestone: Milestone(position: (cards.last?.position ?? -1) + 1, title: "", description: ""), isNew: true) { new in
                    model.updateRoadmap(project.slug, "rocket: add milestone") { $0.milestones.append(new) }
                }
            }
            .background(Color.clear)
        }
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(44)
        .presentationBackground(.ultraThinMaterial)
        .sensoryFeedback(.impact(weight: .medium), trigger: dragging)
        .onAppear { if model.demo, LaunchOptions.screen == "roadmap-new" { adding = true } }
    }

    static let cardFill = Color(white: 0.24).opacity(0.82)

    @ViewBuilder
    private func card(_ m: Milestone, index: Int) -> some View {
        let current = m.status == .inProgress
        HStack(alignment: .center, spacing: 14) {
            if let pic = m.mockupPaths.first {
                MockupImage(project: project, path: pic).frame(width: 92, height: 190)
            } else {
                Image(systemName: UIImage(systemName: m.iconName) != nil ? m.iconName : "circle.dashed")
                    .font(.system(size: 34, weight: .ultraLight))
                    .foregroundStyle(.white)
                    .frame(width: 52)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 6) {
                    Text(m.title).tkFont(15, weight: .semibold).foregroundStyle(.white)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    smallCircle("pencil", "Edit \(m.title)") { editing = m }
                    smallCircle("trash", "Delete \(m.title)") { delete(m) }
                }
                ClampedText(text: m.description, expanded: expanded.contains(m.id), accent: .white) {
                    withAnimation(.snappy) { _ = expanded.insert(m.id) }
                }
                if m.brokenSinceDone {
                    Button { broken = m } label: {
                        Label("A later change broke this", systemImage: "exclamationmark.triangle.fill").tkFont(11, weight: .semibold)
                    }
                    .buttonStyle(.plain).foregroundStyle(.orange)
                }
                if m.mockupStale {
                    Button { Task { await model.redrawPicture(project.slug, m) } } label: {
                        Label("Picture out of date · Redraw", systemImage: "arrow.clockwise").tkFont(11, weight: .semibold)
                    }
                    .buttonStyle(.plain).foregroundStyle(.orange)
                    .accessibilityLabel("Redraw the picture for \(m.title)")
                }
                HStack {
                    if m.status == .done && m.branch != "main" {
                        Text("done on \(m.branch)").tkFont(11).foregroundStyle(.white.opacity(0.5))
                    }
                    Spacer()
                    statusButton(m)
                }
            }
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Self.cardFill))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(current ? appearance.accentColor : Color.white.opacity(0.06), lineWidth: current ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .contextMenu {
            Button { editing = m } label: { Label("Edit", systemImage: "pencil") }
            if m.status != .done {
                Button { play(m) } label: { Label("Start", systemImage: "play.fill") }
                Button { Task { await model.playMilestone(project.slug, m, mode: .guided, bugfix: true) } } label: {
                    Label("Fix a bug here (Guided)", systemImage: "ladybug")
                }
            }
            if !m.commitShas.isEmpty {
                Button(role: .destructive) {
                    Task { if let u = await model.prepareMilestoneUndo(project.slug, m) { undoPlan = (m, u.branch, u.explain) } }
                } label: { Label("Undo this milestone", systemImage: "arrow.uturn.backward") }
            }
            Button(role: .destructive) { delete(m) } label: { Label("Delete", systemImage: "trash") }
        }
        .draggable(m.id) {
            HStack(spacing: 10) {
                Image(systemName: UIImage(systemName: m.iconName) != nil ? m.iconName : "circle.dashed").tkFont(22, weight: .light)
                Text(m.title).tkFont(15, weight: .semibold).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).frame(height: 56)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(white: 0.26)))
        }
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, id != m.id else { return false }
            dragging = id
            withAnimation(.snappy) { move(id, to: m.position) }
            return true
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func statusButton(_ m: Milestone) -> some View {
        if m.status == .done {
            Button { uncheck(m) } label: {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30).background(Self.green, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Done. Tap to mark not started")
        } else {
            Button { play(m) } label: {
                Image(systemName: "play.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(appearance.onAccent)
                    .frame(width: 30, height: 30).background(appearance.accentColor, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start \(m.title)")
        }
    }

    private func smallCircle(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 28, height: 28).background(Circle().fill(Color.white.opacity(0.1)))
                .frame(width: 36, height: 36).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Actions

    /// Play: set in_progress and reopen this milestone's one chat (rule 23). One builds at a time (rule 24).
    private func play(_ m: Milestone) {
        let other = model.roadmap(for: project.slug).milestones.first { $0.status == .inProgress && $0.id != m.id }
        model.updateRoadmap(project.slug, "rocket: start milestone") { r in
            guard let i = r.milestones.firstIndex(where: { $0.id == m.id }) else { return }
            if other == nil { r.milestones[i].status = .inProgress }
            if r.milestones[i].threadId == nil { r.milestones[i].threadId = UUID().uuidString.lowercased() }
        }
        if other == nil, model.buildComputer.isReady {
            let mode = model.project(project.slug)?.mode ?? project.mode
            Task { await model.playMilestone(project.slug, m, mode: mode) }
        }
        onPlay(m)
    }

    private func cancelUndoPlan() {
        guard let u = undoPlan else { return }
        undoPlan = nil
        Task { await model.finishMilestoneUndo(project.slug, u.milestone, branch: u.branch, approve: false) }
    }

    /// Empty roadmap: describe the app and Rocket drafts the milestones (step 4).
    private var planCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(systemName: "map.fill", size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plan with AI").font(.title3.weight(.semibold)).foregroundStyle(.white)
                    Text("Say what the app should do. Rocket drafts the milestones; you edit any of them.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                }
            }
            TextField("e.g. a scoreboard for my five-a-side club", text: $planText, axis: .vertical)
                .lineLimit(2...5)
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(model.pictureCostLine)
                .font(.footnote).foregroundStyle(.white.opacity(0.65))
                .accessibilityIdentifier("pictureCost")
            Button {
                let t = planText
                planText = ""
                Task { await model.planWithAI(project.slug, message: t) }
            } label: { Label("Draft my roadmap", systemImage: "sparkles") }
            .buttonStyle(AccentButtonStyle(enabled: !planText.trimmingCharacters(in: .whitespaces).isEmpty))
            .disabled(planText.trimmingCharacters(in: .whitespaces).isEmpty || model.buildComputer.runningJob[project.slug] != nil)
            Text("Or tap + to add one yourself.").font(.footnote).foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.top, 20).padding(.bottom, 8)
    }

    /// Tapping a green tick: back to not started, code untouched, 5-second Undo.
    private func uncheck(_ m: Milestone) {
        let before = m
        model.updateRoadmap(project.slug, "rocket: uncheck milestone") { r in
            if let i = r.milestones.firstIndex(where: { $0.id == m.id }) { r.milestones[i].status = .pending; r.milestones[i].doneBy = nil }
        }
        showUndo("“\(m.title)” marked not started") {
            model.updateRoadmap(project.slug, "rocket: undo uncheck") { r in
                if let i = r.milestones.firstIndex(where: { $0.id == before.id }) { r.milestones[i] = before }
            }
        }
    }

    private func delete(_ m: Milestone) {
        model.updateRoadmap(project.slug, "rocket: delete milestone") { $0.milestones.removeAll { $0.id == m.id } }
        showUndo("“\(m.title)” removed") {
            model.updateRoadmap(project.slug, "rocket: undo delete") { r in
                if !r.milestones.contains(where: { $0.id == m.id }) { r.milestones.append(m) }
            }
        }
    }

    private func move(_ id: String, to position: Int) {
        model.updateRoadmap(project.slug, "rocket: reorder milestones") { r in
            var list = r.ordered
            guard let from = list.firstIndex(where: { $0.id == id }), let to = list.firstIndex(where: { $0.position == position }) else { return }
            let item = list.remove(at: from)
            list.insert(item, at: to)
            for (i, var m) in list.enumerated() { m.position = i; list[i] = m }
            r.milestones = list
        }
    }

    private func showUndo(_ text: String, _ action: @escaping () -> Void) {
        let u = PendingUndo(text: text) { action(); undo = nil }
        withAnimation { undo = u }
        Task {
            try? await Task.sleep(for: .seconds(5))
            if undo?.id == u.id { withAnimation { undo = nil } }
        }
    }
}

/// Description clamped to 4 lines, with an accent "Read more" only when it's actually cut off.
struct ClampedText: View {
    var text: String
    var expanded: Bool
    var accent: Color
    var onMore: () -> Void
    @State private var fullHeight: CGFloat = 0
    @State private var clampedHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .tkFont(12.5)
                .foregroundStyle(.white.opacity(0.55))
                .lineSpacing(1.5)
                .lineLimit(expanded ? nil : 3)
                .background(GeometryReader { g in Color.clear.onAppear { clampedHeight = g.size.height }.onChange(of: g.size.height) { _, h in clampedHeight = h } })
                .background(
                    Text(text).tkFont(12.5).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true).hidden()
                        .background(GeometryReader { g in Color.clear.onAppear { fullHeight = g.size.height }.onChange(of: g.size.height) { _, h in fullHeight = h } })
                )
            if !expanded && fullHeight > clampedHeight + 1 {
                Button("Read more", action: onMore).tkFont(12.5, weight: .semibold).foregroundStyle(accent)
                    .frame(minHeight: 28)
            }
        }
    }
}

/// Diagonal dotted path: 2 pt round dots 10 pt apart, green under finished cards.
struct DottedConnector: View {
    var fromLeft: Bool
    var done: Bool

    var body: some View {
        SwiftUI.Canvas { ctx, size in
            let start = CGPoint(x: fromLeft ? size.width * 0.38 : size.width * 0.62, y: 0)
            let end = CGPoint(x: fromLeft ? size.width * 0.62 : size.width * 0.38, y: size.height)
            let len = hypot(end.x - start.x, end.y - start.y)
            let n = max(1, Int(len / 10))
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n)
                let p = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2)),
                         with: .color(done ? RoadmapBoard.green : .white.opacity(0.45)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// New Milestone / Milestone: Title, Icon, Description (and Status when editing), on a dark sheet.
struct MilestoneEditor: View {
    @State var milestone: Milestone
    var isNew: Bool
    var save: (Milestone) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @FocusState private var focus: Field?
    enum Field { case title, icon, description }

    var body: some View {
        let valid = !milestone.title.trimmingCharacters(in: .whitespaces).isEmpty
        VStack(spacing: 0) {
            ZStack {
                Text(isNew ? "New Milestone" : "Milestone").tkFont(17, weight: .semibold)
                HStack {
                    GlassCircle(systemName: "xmark", accentGlyph: true, label: "Cancel") { dismiss() }
                    Spacer()
                    Button { save(milestone); dismiss() } label: {
                        Image(systemName: "checkmark").font(.system(size: 16, weight: .bold))
                            .foregroundStyle(valid ? appearance.onAccent : .white.opacity(0.35))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(valid ? appearance.accentColor : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .disabled(!valid)
                    .accessibilityLabel("Save")
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    label("Title")
                    TextField("What to build", text: $milestone.title)
                        .focused($focus, equals: .title)
                        .padding(.horizontal, 14).frame(minHeight: 48).modifier(EditorWell())
                    label("Icon").padding(.top, 10)
                    HStack(spacing: 10) {
                        Image(systemName: UIImage(systemName: milestone.iconName) != nil ? milestone.iconName : "circle.dashed")
                            .tkFont(22, weight: .light).frame(width: 30)
                        TextField("e.g. trophy", text: Binding(
                            get: { milestone.iconName == "circle.dashed" ? "" : milestone.iconName.replacingOccurrences(of: ".", with: " ") },
                            set: { v in
                                let w = v.lowercased().trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: ".")
                                milestone.iconName = w.isEmpty ? "circle.dashed" : w
                            }))
                            .focused($focus, equals: .icon)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    .padding(.horizontal, 14).frame(minHeight: 48).modifier(EditorWell())
                    Text("One simple object, drawn as a line icon for this milestone.")
                        .tkFont(12).foregroundStyle(.white.opacity(0.45)).padding(.horizontal, 4)
                    label("Description").padding(.top, 10)
                    TextField("", text: $milestone.description, axis: .vertical)
                        .focused($focus, equals: .description)
                        .lineLimit(6...14)
                        .padding(14).modifier(EditorWell())
                    if !isNew {
                        HStack {
                            Text("Status").tkFont(15)
                            Spacer()
                            Menu {
                                Picker("Status", selection: $milestone.status) {
                                    Text("Not started").tag(MilestoneStatus.pending)
                                    Text("In progress").tag(MilestoneStatus.inProgress)
                                    Text("Done").tag(MilestoneStatus.done)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(statusTitle)
                                    Image(systemName: "chevron.up.chevron.down").tkFont(10, weight: .semibold)
                                }
                                .tkFont(15).foregroundStyle(.white.opacity(0.6))
                            }
                        }
                        .padding(.horizontal, 14).frame(minHeight: 52).modifier(EditorWell())
                        .padding(.top, 18)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .presentationCornerRadius(40)
        .presentationBackground(Color(RGB(hex: "#1C1C1E")!))
        .onAppear { if isNew { focus = .title } }
    }

    private var statusTitle: String {
        switch milestone.status {
        case .pending: return "Not started"
        case .inProgress: return "In progress"
        case .done: return "Done"
        }
    }

    private func label(_ s: String) -> some View {
        Text(s).tkFont(13, weight: .semibold).foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 4)
    }
}

private struct EditorWell: ViewModifier {
    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
    }
}

/// A milestone picture from the project's repository.
extension MockupImage {
    /// The screenshot run's stand-in for a drawn card picture.
    static func demoPicture() -> UIImage {
        let size = CGSize(width: 300, height: 620)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.08, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            ("Scores" as NSString).draw(at: CGPoint(x: 22, y: 50), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.white])
            for i in 0..<5 {
                UIColor(white: 0.18, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: 18, y: 110 + CGFloat(i) * 92, width: 264, height: 76), cornerRadius: 16).fill()
                (["Lions 3 – 1 Hawks", "Owls 2 – 2 Foxes", "Bears 0 – 4 Lions", "Hawks 1 – 0 Owls", "Foxes 5 – 3 Bears"][i] as NSString)
                    .draw(at: CGPoint(x: 34, y: 136 + CGFloat(i) * 92), withAttributes: [.font: UIFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: UIColor.white])
            }
            UIColor(white: 0.92, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 226, y: 556, width: 50, height: 50)).fill()
        }
    }
}

struct MockupImage: View {
    let project: Project
    let path: String
    @Environment(AppModel.self) private var model
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else { RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: path) {
            if model.demo { image = Self.demoPicture(); return }
            guard let api = model.api, let owner = model.storageOwner else { return }
            // Card pictures the AI drew live in rocket-data; older ones in the project itself.
            let inData = path.hasPrefix("projects/")
            if let d = try? await api.getRaw(owner: owner, repo: inData ? RocketDataRepo.name : project.repo, path: path,
                                             ref: inData ? nil : project.branch) { image = UIImage(data: d) }
        }
    }
}
