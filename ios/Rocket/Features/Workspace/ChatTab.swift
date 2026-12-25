import SwiftUI
import RocketCore

struct ChatTab: View {
    let project: Project
    @Binding var openMilestoneId: String?
    @Binding var showRoadmap: Bool
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var draft = ""
    @State private var attachments: [Attachment] = []
    @State private var skill: String?
    @State private var goBackTo: ChatMessage?
    /// Edit: the message being rewritten (sent in its place).
    @State private var editing: ChatMessage?
    @State private var warnDismissed: Set<String> = []
    @State private var nearBottom = true
    @State private var showScrollDown = false
    @State private var userScrolling = false
    /// Sending while a run is going: Steer, Queue or Stop & send.
    @State private var choosingSend = LaunchOptions.screen == "workspace-steer"

    /// Changes as the running job's steps come in (a new step, or about two more lines of thinking).
    private var liveTick: Int {
        let evs = model.buildComputer.events[project.slug] ?? []
        return evs.count * 1000 + (evs.last?.text.count ?? 0) / 120
    }

    var body: some View {
        let milestone = model.roadmap(for: project.slug).milestones.first { $0.id == openMilestoneId }
        VStack(spacing: 0) {
            if let milestone {
                HStack(spacing: 8) {
                    Text("ROADMAP MILESTONE").font(.caption2.weight(.bold)).kerning(0.8).foregroundStyle(appearance.accentText)
                    Text(milestone.title).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Button { openMilestoneId = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .frame(minWidth: 44, minHeight: 32)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(appearance.accentColor.opacity(0.10))
            }
            if model.chats(project.slug).count > 1 { ChatSwitcher(slug: project.slug).padding(.top, 2) }
            ScrollViewReader { proxy in
            ScrollView {
                // A plain VStack: LazyVStack estimates off-screen row heights and corrects them as rows
                // appear, which made the messages jump up and down.
                VStack(alignment: .leading, spacing: 18) {
                    let msgs = model.visibleThread(project.slug)
                    let lastReply = msgs.last(where: { $0.role == .assistant })?.id
                    if msgs.isEmpty {
                        VStack(spacing: 12) {
                            RocketMark(size: 52)
                            Text("Describe what you want, and Rocket plans and builds it here.")
                                .tkFont(16).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 30).padding(.top, 60)
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(msgs) { m in
                        MessageRow(message: m, slug: project.slug, canGoBack: model.currentChat(project.slug)?.isFork != true,
                                   fork: { Task { await model.forkChat(project.slug, from: m) } },
                                   goBack: { goBackTo = m },
                                   edit: editAction(m),
                                   regenerate: m.id == lastReply ? regenerateAction(m) : nil,
                                   implement: m.id == lastReply ? implementAction(m) : nil)
                            .id(m.id)
                    }
                    let count = model.roadmap(for: project.slug).milestones.count
                    if count > 0 {
                        RoadmapEventRow(text: "\(count) milestones on the", link: "roadmap") { showRoadmap = true }
                    }
                    if model.buildComputer.runningJob[project.slug] != nil {
                        WorkingCard(slug: project.slug)
                    }
                    if !buildComputerReady { BuildComputerCard() }
                    Color.clear.frame(height: 1).id("chatBottom")
                }
                .padding(16)
            }
            // Opens at the latest message (initial offset only). Size changes never move the list by themselves,
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(nil, for: .sizeChanges)
            .defaultScrollAnchor(.top, for: .alignment)
            .onScrollPhaseChange { _, phase in userScrolling = phase == .interacting || phase == .decelerating || phase == .tracking }
            .onScrollGeometryChange(for: CGFloat.self) { g in
                max(0, g.contentSize.height - g.containerSize.height - g.contentOffset.y)
            } action: { _, distance in
                // Hysteresis: the arrow shows only when clearly scrolled up, and hides only when back near the bottom.
                var t = Transaction(); t.disablesAnimations = true
                if distance > 220 { if !showScrollDown { withTransaction(t) { showScrollDown = true } } }
                else if distance < 60 { if showScrollDown { withTransaction(t) { showScrollDown = false } } }
                var t2 = Transaction(); t2.disablesAnimations = true
                withTransaction(t2) { nearBottom = distance < 120 }
            }
            .onChange(of: liveTick) { _, _ in
                // The live steps grow (thinking streams in): stay with them if the owner is at the bottom.
                guard nearBottom, !userScrolling else { return }
                proxy.scrollTo("chatBottom", anchor: .bottom)
            }
            .onChange(of: model.visibleThread(project.slug).count) { old, new in
                // A new message scrolls into view only if the user was already at the bottom and isn't scrolling.
                guard new > old, nearBottom, !userScrolling else { return }
                proxy.scrollTo("chatBottom", anchor: .bottom)
            }
            .overlay(alignment: .bottom) {
                // The arrow animates on its own: an animation on the whole ScrollView also animated the messages' layout
                // whenever the Building card came or went (it moves "near the bottom" on and off), leaving empty gaps.
                Group { if showScrollDown {
                    Button { withAnimation(.snappy) { proxy.scrollTo("chatBottom", anchor: .bottom) } } label: {
                        Image(systemName: "arrow.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.regularMaterial))
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    .accessibilityLabel("Scroll to the latest message")
                } }
                .animation(.snappy, value: showScrollDown)
            }
            }
            if let milestone {
                Text(milestone.description)
                    .font(.footnote).lineLimit(2)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(appearance.onAccent)
                    .background(appearance.accentColor.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 12)
            }
            if draft.hasPrefix("/") {
                SkillPicker(query: String(draft.dropFirst())) { picked in
                    skill = picked
                    draft = ""
                }
                .padding(.horizontal, 12).padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let skill {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars").font(.caption.weight(.bold))
                    Text("Using the skill “\(skill)”").font(.caption.weight(.semibold))
                    Button { self.skill = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Stop using \(skill)")
                }
                .foregroundStyle(appearance.accentText)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(appearance.accentColor.opacity(0.14), in: Capsule())
                .padding(.bottom, 4)
            }
            if fraction >= ChatContext.warnAt, !warnDismissed.contains(model.chatKey(project.slug)) {
                HStack(spacing: 8) {
                    ContextRing(fraction: fraction, size: 16)
                    Text("This chat is \(Int((fraction * 100).rounded()))% full. Compact it to keep going.").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if model.canCompact(project.slug) {
                        Button("Compact") { Task { await model.compactChat(project.slug) } }
                            .font(.caption.weight(.semibold)).foregroundStyle(appearance.accentText).frame(minHeight: 32)
                    }
                    Button { warnDismissed.insert(model.chatKey(project.slug)) } label: { Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
                        .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Hide")
                }
                .padding(.horizontal, 14).padding(.vertical, 2)
                .background(Color.primary.opacity(0.05), in: Capsule())
                .padding(.horizontal, 12).padding(.bottom, 6)
                .accessibilityIdentifier("contextWarning")
            }
            if model.liveStopped[project.slug] != nil {
                LiveStoppedBar(slug: project.slug)
                    .padding(.horizontal, 12).padding(.bottom, 6)
            }
            if model.limitPaused[project.slug] != nil {
                HStack(spacing: 8) {
                    Image(systemName: "fuelpump.fill").foregroundStyle(.orange)
                    Text("Paused: this run's spending limit reached").font(.caption.weight(.semibold))
                    Spacer(minLength: 4)
                    Button("Carry on") { Task { await model.carryOnAfterLimit(project.slug) } }
                        .font(.caption.weight(.semibold)).foregroundStyle(appearance.accentText).frame(minHeight: 32)
                        .accessibilityIdentifier("carryOn")
                }
                .padding(.horizontal, 14).padding(.vertical, 2)
                .background(Color.primary.opacity(0.05), in: Capsule())
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
            ForEach(model.queuedChats[project.slug] ?? []) { q in
                HStack(spacing: 6) {
                    Image(systemName: "clock").font(.caption.weight(.bold))
                    Text("Queued: \(q.text.isEmpty ? "files" : q.text)").font(.caption.weight(.semibold)).lineLimit(1)
                    Button { model.unqueue(project.slug, q.id) } label: { Image(systemName: "xmark.circle.fill") }
                        .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Don't send this")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12).padding(.vertical, 2)
                .background(Color.primary.opacity(0.06), in: Capsule())
                .padding(.bottom, 4)
            }
            if let editing {
                HStack(spacing: 6) {
                    Image(systemName: "pencil").font(.caption.weight(.bold))
                    Text("Editing your message").font(.caption.weight(.semibold))
                    Button { self.editing = nil; draft = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .frame(minWidth: 32, minHeight: 32).accessibilityLabel("Stop editing")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: Capsule())
                .padding(.bottom, 4)
                .id(editing.id)
            }
            Composer(draft: $draft, attachments: $attachments, placeholder: model.planMode[project.slug] == true ? "Plan a change…" : "Ask for a change…",
                     canSend: !draft.hasPrefix("/"),
                     memory: fraction, slug: project.slug) {
                let text = draft
                // While it's working: steer it, queue this, or stop and send.
                if !idle, editing == nil { choosingSend = true; return }
                if let edited = editing {
                    editing = nil; draft = ""
                    Task { await model.editAndResend(project.slug, message: edited, text: text) }
                    return
                }
                let use = skill
                let photos = attachments.photos, files = attachments.files
                draft = ""
                skill = nil
                attachments = []
                Task { await model.sendChat(text, slug: project.slug, milestoneId: openMilestoneId, skill: use, images: photos, files: files) }
            }
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
        .confirmationDialog("Rocket is still working", isPresented: $choosingSend, titleVisibility: .visible) {
            Button("Steer: tell it now") { send { text, _, _ in await model.steer(project.slug, text: text) } }
            Button("Queue: send when it's done") { send { text, photos, files in model.queueChat(project.slug, text: text, images: photos, files: files) } }
            Button("Stop & send", role: .destructive) { send { text, photos, files in await model.stopAndSend(project.slug, text: text, images: photos, files: files) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Steering reaches it after the step it's on, without stopping it.")
        }
        .confirmationDialog("Go back to this point?", isPresented: Binding(get: { goBackTo != nil }, set: { if !$0 { goBackTo = nil } }), titleVisibility: .visible) {
            Button("Go back") { if let m = goBackTo { Task { await model.goBack(project.slug, to: m) } }; goBackTo = nil }
            Button("Cancel", role: .cancel) { goBackTo = nil }
        } message: {
            Text("The app's files go back to how they were after this reply. It's saved as a new checkpoint, so later work isn't lost and you can go forward again.")
        }
        .overlay { if model.busy { ProgressView().padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
        .onAppear {
            if model.demo, LaunchOptions.screen == "workspace-skills" { draft = "/" }
            if model.demo, LaunchOptions.screen == "workspace-markup", attachments.isEmpty {
                draft = "Make this button bigger"
                let size = CGSize(width: 390, height: 700)
                let img = UIGraphicsImageRenderer(size: size).image { ctx in
                    UIColor(white: 0.1, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
                    UIColor(white: 0.2, alpha: 1).setFill()
                    for i in 0..<4 { UIBezierPath(roundedRect: CGRect(x: 24, y: 120 + CGFloat(i) * 110, width: 342, height: 90), cornerRadius: 18).fill() }
                    UIColor(white: 0.92, alpha: 1).setFill()
                    UIBezierPath(roundedRect: CGRect(x: 140, y: 600, width: 110, height: 36), cornerRadius: 18).fill()
                    ("Scores" as NSString).draw(at: CGPoint(x: 24, y: 60), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.white])
                }
                attachments = [Composer.attachment(jpeg: img.jpegData(compressionQuality: 0.8) ?? Data(), image: img)]
            }
            if model.demo, LaunchOptions.screen == "workspace-photos", attachments.isEmpty {
                draft = "Make the header match these"
                attachments = [UIColor.systemTeal, .systemOrange, .systemPurple].map { c in
                    let img = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { ctx in
                        c.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
                    }
                    return Attachment(jpeg: img.jpegData(compressionQuality: 0.8) ?? Data(), thumb: img)
                }
            }
        }
        .task {
            await model.loadThread(project.slug)
            await model.loadSkills(project.slug)
            await model.loadContextParts(project.slug)
        }
    }

    private var buildComputerReady: Bool { model.buildComputer.isReady }

    private var idle: Bool { model.buildComputer.runningJob[project.slug] == nil }

    /// Clears the chat bar and hands its text and files to `action`.
    private func send(_ action: @escaping (String, [Data], [PickedFile]) async -> Void) {
        let text = draft, photos = attachments.photos, files = attachments.files
        draft = ""; attachments = []
        Task { await action(text, photos, files) }
    }

    private func editAction(_ m: ChatMessage) -> (() -> Void)? {
        guard idle else { return nil }
        return { editing = m; draft = AppModel.asked(m.text) }
    }

    private func regenerateAction(_ m: ChatMessage) -> (() -> Void)? {
        guard idle else { return nil }
        return { Task { await model.regenerate(project.slug, reply: m) } }
    }

    private func implementAction(_ m: ChatMessage) -> (() -> Void)? {
        guard idle, model.planReplies.contains(m.id) else { return nil }
        return { Task { await model.implementPlan(project.slug) } }
    }

    /// How much of the selected model's context window this chat uses (the API's count when there is one).
    private var fraction: Double { model.contextFraction(project.slug) }

}

/// A fenced code block in a reply: monospaced, scrolls sideways, its own Copy button.
struct CodeBlock: View {
    var language: String
    var code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "Code" : language).tkFont(12, weight: .medium).foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").tkFont(12, weight: .semibold)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .frame(minHeight: 32)
                .accessibilityLabel(copied ? "Copied" : "Copy code")
            }
            .padding(.horizontal, 12).padding(.top, 4)
            ScrollView(.horizontal) {
                Text(code).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 2)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

struct MessageRow: View {
    let message: ChatMessage
    var slug: String = ""
    var canGoBack = true
    var fork: (() -> Void)? = nil
    var goBack: (() -> Void)? = nil
    /// Owner messages: rewrite and send again. Latest reply: ask again.
    var edit: (() -> Void)? = nil
    var regenerate: (() -> Void)? = nil
    /// Plan Mode reply: build the plan.
    var implement: (() -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var showSummary = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        switch message.role {
        case .system: notice(t)
        case .summary: summary(t)
        default:
            HStack {
                if message.role == .owner {
                    Spacer(minLength: 56)
                    let steering = message.text.hasPrefix("Steering: ")
                    VStack(alignment: .trailing, spacing: 3) {
                        if steering {
                            Label("Steering", systemImage: "arrow.turn.down.right").tkFont(11, weight: .semibold).foregroundStyle(t.secondary)
                        }
                        Text(steering ? String(message.text.dropFirst("Steering: ".count)) : message.text)
                            .tkFont(16)
                            .padding(.horizontal, 16).padding(.vertical, 11)
                            .foregroundStyle(t.text)
                            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(t.dark ? Color(white: 0.17) : Color(white: 0.92)))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(t.text.opacity(t.dark ? 0.08 : 0.04), lineWidth: 0.5))
                            .contextMenu { menu }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        // "Worked for 1m 12s ›": what the AI thought and did for this reply.
                        let steps = message.steps ?? []
                        if !steps.isEmpty || (message.workedMs ?? 0) >= 1000 {
                            WorkedRow(steps: steps, workedMs: message.workedMs)
                        }
                        ForEach(Array(MessageSegment.split(shownText).enumerated()), id: \.offset) { _, seg in
                            switch seg {
                            case .text(let s):
                                Text(Self.rich(s)).tkFont(16).lineSpacing(3).foregroundStyle(t.text)
                            case .code(let lang, let code):
                                CodeBlock(language: lang, code: code)
                            }
                        }
                        // Files the AI sent (an .ipa, a zip…): download right here.
                        ForEach(message.files ?? []) { FileCard(file: $0) }
                        if let sha = message.commitSha, !model.notVersions.contains(message.id) { VersionCard(slug: slug, sha: sha, at: message.createdAt) }
                        if let implement {
                            Button(action: implement) { Text("Implement").padding(.horizontal, 18) }
                                .buttonStyle(AccentPillStyle(height: 38))
                                .fixedSize()
                                .accessibilityIdentifier("implementPlan")
                        }
                        if model.failedReplies.contains(message.id), let regenerate {
                            Button(action: regenerate) { Label("Try again", systemImage: "arrow.clockwise") }
                                .tkFont(14, weight: .semibold).foregroundStyle(appearance.accentText)
                                .frame(minHeight: 36)
                                .accessibilityIdentifier("retryReply")
                        }
                        if model.failedReplies.contains(message.id),
                           (model.threads[model.chatKey(slug)] ?? []).contains(where: { $0.commitSha != nil }) {
                            Button { Task { await model.goBackToLastWorking(slug) } } label: {
                                Label("Go back to last working", systemImage: "clock.arrow.circlepath")
                            }
                            .tkFont(14, weight: .semibold).foregroundStyle(appearance.accentText)
                            .frame(minHeight: 36)
                        }
                        if model.finishedReplies.contains(message.id) {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Roadmap finished", systemImage: "flag.checkered").tkFont(15, weight: .semibold).foregroundStyle(t.text)
                                Button { Task { await model.moreIdeas(slug) } } label: { Text("More Ideas").padding(.horizontal, 18) }
                                    .buttonStyle(AccentPillStyle(height: 38))
                                    .fixedSize()
                                    .accessibilityIdentifier("moreIdeas")
                            }
                            .padding(.top, 2)
                        }
                    }
                    .contextMenu { menu }
                    Spacer(minLength: 24)
                }
            }
        }
    }

    /// The AI's replies may carry simple markdown and links (like a published app's address).
    /// The reply without its "Saved as a checkpoint" line; the version card under it says that.
    private var shownText: String {
        guard message.commitSha != nil else { return message.text }
        return message.text.components(separatedBy: "\n\nSaved as a checkpoint (").first ?? message.text
    }

    /// Formatted text by its source: the chat redraws several times a second while a run streams, and parsing every
    /// message's markdown and links each time made the phone work hard on long chats.
    private static let richCache: NSCache<NSString, RichBox> = { let c = NSCache<NSString, RichBox>(); c.countLimit = 600; return c }()
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    final class RichBox { let value: AttributedString; init(_ v: AttributedString) { value = v } }

    static func rich(_ s: String) -> AttributedString {
        if let hit = richCache.object(forKey: s as NSString) { return hit.value }
        let out = makeRich(s)
        richCache.setObject(RichBox(out), forKey: s as NSString)
        return out
    }

    private static func makeRich(_ s: String) -> AttributedString {
        let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if var a = try? AttributedString(markdown: s, options: opts) {
            // Plain addresses become tappable too.
            if let det = linkDetector {
                let plain = String(a.characters)
                for m in det.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
                    guard let url = m.url, let r = Range(m.range, in: plain),
                          let lo = AttributedString.Index(r.lowerBound, within: a), let hi = AttributedString.Index(r.upperBound, within: a) else { continue }
                    if a[lo..<hi].link == nil { a[lo..<hi].link = url }
                }
            }
            return a
        }
        return AttributedString(s)
    }

    @ViewBuilder private var menu: some View {
        Button { UIPasteboard.general.string = message.text } label: { Label("Copy", systemImage: "doc.on.doc") }
        ShareLink(item: message.text) { Label("Share", systemImage: "square.and.arrow.up") }
        if message.role == .owner, let edit { Button(action: edit) { Label("Edit", systemImage: "pencil") } }
        if message.role == .assistant, let regenerate { Button(action: regenerate) { Label("Regenerate", systemImage: "arrow.clockwise") } }
        if let fork, !model.demo { Button(action: fork) { Label("Fork from here", systemImage: "arrow.triangle.branch") } }
        if message.commitSha != nil, canGoBack, let goBack, !model.demo {
            Button(action: goBack) { Label("Go back to this point", systemImage: "clock.arrow.circlepath") }
        }
    }

    /// "Continued in …" / "Forked from …": tap to open the linked chat.
    private func notice(_ t: TK) -> some View {
        let chat = model.currentChat(slug)
        let target = message.text.hasPrefix("Continued in") ? chat?.continuedIn : message.text.hasPrefix("Forked from") ? chat?.forkedFrom : nil
        return Button { if let target { Task { await model.openChat(slug, target) } } } label: {
            HStack(spacing: 6) {
                Image(systemName: message.text.hasPrefix("Forked") ? "arrow.triangle.branch" : message.text.hasPrefix("Went back") ? "clock.arrow.circlepath" : "arrow.right.circle")
                Text(message.text).multilineTextAlignment(.center)
                if target != nil { Image(systemName: "chevron.right").tkFont(10, weight: .semibold) }
            }
            .tkFont(13).foregroundStyle(t.secondary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain).disabled(target == nil)
    }

    /// The carried-over summary at the top of a continued chat.
    private func summary(_ t: TK) -> some View {
        let parts = message.text.components(separatedBy: "\n\n")
        let head = parts.first ?? ""
        let body = parts.dropFirst().joined(separator: "\n\n")
        let from = message.id.hasPrefix("compact-") ? nil : model.currentChat(slug)?.continuedFrom
        return VStack(alignment: .leading, spacing: 8) {
            Button { if let from { Task { await model.openChat(slug, from) } } } label: {
                HStack(spacing: 6) {
                    Image(systemName: message.id.hasPrefix("compact-") ? "rectangle.compress.vertical" : "arrow.left.circle")
                    Text(head)
                    Spacer(minLength: 0)
                }
                .tkFont(13, weight: .semibold).foregroundStyle(t.secondary)
            }
            .buttonStyle(.plain).disabled(from == nil)
            if !body.isEmpty {
                Text(body).tkFont(13).foregroundStyle(t.text.opacity(0.8)).lineLimit(showSummary ? nil : 3)
                Button(showSummary ? "Show less" : "Read the summary") { withAnimation(.snappy) { showSummary.toggle() } }
                    .tkFont(13, weight: .semibold).foregroundStyle(appearance.accentText)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(t.raised.opacity(0.6)))
    }
}

/// Picks which of the project's chats is on screen (shown once a project has more than one).
struct ChatSwitcher: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var renaming = false
    @State private var name = ""

    var body: some View {
        let current = model.currentChat(slug)
        Menu {
            ForEach(model.chats(slug)) { c in
                Button { Task { await model.openChat(slug, c.id) } } label: {
                    if c.id == model.chatKey(slug) { Label(c.title, systemImage: "checkmark") }
                    else { Label(c.title, systemImage: c.isFork ? "arrow.triangle.branch" : "bubble.left") }
                }
            }
            Divider()
            Button { name = current?.title ?? ""; renaming = true } label: { Label("Rename this chat", systemImage: "pencil") }
            Button(role: .destructive) { model.deleteChat(slug, model.chatKey(slug)) } label: { Label("Delete this chat", systemImage: "trash") }
        } label: {
            HStack(spacing: 6) {
                if current?.isFork == true { Image(systemName: "arrow.triangle.branch").tkFont(12, weight: .semibold) }
                Text(current?.title ?? "New chat").tkFont(13, weight: .semibold).lineLimit(1)
                Image(systemName: "chevron.down").tkFont(10, weight: .bold)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 14).frame(height: 32)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .accessibilityLabel("Chats")
        .alert("Rename chat", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Save") { model.renameChat(slug, model.chatKey(slug), to: name) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// UI-event rows ("5 milestones added to roadmap") are part of the screen, never the transcript (rule 26).
struct RoadmapEventRow: View {
    var text: String
    var link: String
    var open: () -> Void
    @Environment(Appearance.self) private var appearance

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "map.fill").foregroundStyle(appearance.accentColor)
                Text(text).foregroundStyle(.secondary)
                Text(link).fontWeight(.semibold).foregroundStyle(.primary)
                Image(systemName: "chevron.right").tkFont(11, weight: .semibold).foregroundStyle(.tertiary)
            }
            .tkFont(14)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

/// Live progress of one change: "Working for 36s", then the AI's steps as they happen (its thinking word by word,
/// what it did, notes) in a box that keeps the newest line in view, a spinner, Ask First cards and Stop.
struct WorkingCard: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    @State private var folded = false

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let bc = model.buildComputer
        let job = bc.runningJob[slug]
        let evs = (bc.events[slug] ?? []).filter { $0.jobId == job }
        let items = Self.items(evs)
        let asks = evs.filter { $0.type == "needs_answer" }.suffix(2)
        // A phone step (reading a web page, the calendar) says what it's waiting on instead of "Thinking…".
        let now = evs.last.flatMap { $0.type == "phone_request" ? $0.text : nil }
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { folded.toggle() } } label: {
                HStack(spacing: 6) {
                    if let start = job.flatMap({ bc.jobStarted[$0] }) {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text("Working for \(StepLines.duration(Int(ctx.date.timeIntervalSince(start))))")
                                .monospacedDigit()
                        }
                    } else {
                        Text("Working")
                    }
                    if !items.isEmpty {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.tertiary)
                            .rotationEffect(.degrees(folded ? 0 : 90))
                    }
                    Spacer(minLength: 0)
                }
                .tkFont(15, weight: .semibold).foregroundStyle(t.text)
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(items.isEmpty)
            .accessibilityLabel(folded ? "Working. Show the steps" : "Working. Hide the steps")
            if let s = StepLines.summary(items.map(\.step)) {
                Text(s).tkFont(13).foregroundStyle(t.tertiary).padding(.top, -6)
            }
            if !folded, !items.isEmpty { StepBox(items: items) }
            if asks.isEmpty {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small).frame(width: 22, height: 22)
                    Text(now ?? (items.isEmpty ? "Starting…" : "Thinking…")).tkFont(15, weight: .medium).foregroundStyle(t.text)
                        .lineLimit(2)
                }
            }
            ForEach(Array(asks)) { ev in
                VStack(alignment: .leading, spacing: 8) {
                    Text(ev.text).tkFont(15).foregroundStyle(t.text)
                    HStack {
                        Button("Approve") { Task { await model.buildComputer.answer(ev, approve: true) } }
                            .buttonStyle(AccentButtonStyle())
                        Button("Not now") { Task { await model.buildComputer.answer(ev, approve: false) } }
                            .frame(minHeight: 44)
                    }
                }
                .padding(14)
                .cardSurface(radius: 20)
            }
            Button("Stop") { Task { await model.stopChat(slug: slug) } }
                .tkFont(14, weight: .medium).foregroundStyle(t.secondary)
                .padding(.horizontal, 14).frame(minHeight: 34)
                .background(Capsule().strokeBorder(t.hairline))
                .padding(.leading, 32)
                .accessibilityLabel("Stop building")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    /// The live lines as steps: thoughts, tool steps, notes, and a build's "Step 2: …" lines.
    static func items(_ evs: [WorkerEvent]) -> [StepRows.Item] {
        evs.compactMap { ev -> StepRows.Item? in
            let id = ev.id.uuidString
            switch ev.type {
            case "progress":
                switch ev.kind {
                case "thought": return .init(id: id, step: ChatStep(kind: "thought", text: ev.text))
                case "tool": return .init(id: id, step: ChatStep(kind: "tool", name: ev.tool, ok: ev.ok, target: ev.target, input: ev.input, output: ev.output))
                default: return ev.text.isEmpty ? nil : .init(id: id, step: ChatStep(kind: "note", text: ev.text))
                }
            case "step": return .init(id: id, step: ChatStep(kind: "note", text: ev.text))
            default: return nil
            }
        }
    }
}

/// A version the build saved (a checkpoint), shown under the reply that made it.
struct VersionCard: View {
    let slug: String
    let sha: String
    let at: Date
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        HStack(spacing: 12) {
            if let p = model.projects.projects.first(where: { $0.slug == slug }) { AppThumb(project: p, size: 40) }
            VStack(alignment: .leading, spacing: 1) {
                Text("Version saved").tkFont(15, weight: .bold).foregroundStyle(t.text)
                Text("\(sha.prefix(7)) · \(shortAgo(at))").tkFont(13).foregroundStyle(t.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(TK.done)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: 300, alignment: .leading)
        .cardSurface(radius: 20)
    }
}

/// Shown until the build computer is running. It sets itself up on the first request; progress shows here.
struct BuildComputerCard: View {
    /// In a chat the card only shows while getting ready or after a problem; Settings shows it always.
    var alwaysShow = false
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var showDetails = false

    var body: some View {
        let bc = model.buildComputer
        switch bc.status {
        case .working(let step):
            HStack(spacing: 12) {
                ProgressView()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Getting ready to build").tkFont(15, weight: .semibold)
                    Text(step.components(separatedBy: "\n").first ?? step).tkFont(13).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .modifier(CardChrome())
        case .failed(let why):
            VStack(alignment: .leading, spacing: 12) {
                Text("Couldn't get ready to build").tkFont(15, weight: .semibold)
                Text(plain(why)).tkFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { Task { await model.retryBuildComputer() } } label: { Text("Try again").frame(maxWidth: .infinity) }
                    .buttonStyle(AccentPillStyle(height: 44))
                DisclosureGroup("Details", isExpanded: $showDetails) {
                    Text(bc.failureDetail ?? why).tkFont(12, design: .monospaced).foregroundStyle(.secondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                }
                .tkFont(13, weight: .medium).tint(.secondary)
            }
            .modifier(CardChrome())
        case .ready:
            if alwaysShow {
                HStack {
                    Label("Ready to build", systemImage: "checkmark.circle.fill").foregroundStyle(TK.done).tkFont(15, weight: .medium)
                    Spacer()
                }
                .modifier(CardChrome())
            }
        case .notSetUp:
            if alwaysShow {
                VStack(alignment: .leading, spacing: 10) {
                    if let b = bc.blocker(for: model) {
                        Text(b).tkFont(14).foregroundStyle(.secondary)
                    } else {
                        Text("Gets ready by itself when you send a message.").tkFont(14).foregroundStyle(.secondary)
                        Button("Get ready now") { Task { await model.retryBuildComputer() } }
                            .tkFont(15, weight: .semibold).foregroundStyle(appearance.accentText)
                    }
                }
                .modifier(CardChrome())
            }
        }
    }

    /// Keep service names out of the headline; the full text stays under Details.
    private func plain(_ s: String) -> String {
        let first = s.components(separatedBy: "\n").first ?? s
        let technical = ["E2B", "sandbox", "template", "HTTP", "Secret"]
        return technical.contains(where: { first.localizedCaseInsensitiveContains($0) }) ? "Something went wrong while starting up. Try again; if it keeps happening, open Details." : first
    }
}

private struct CardChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Typing "/" in the chat bar lists the skills that are switched on for this project (step 9).
struct SkillPicker: View {
    var query: String
    var pick: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

    var body: some View {
        let q = query.lowercased()
        let list = model.skills.filter { !$0.off && (q.isEmpty || $0.name.contains(q) || $0.description.lowercased().contains(q)) }
        VStack(alignment: .leading, spacing: 0) {
            Label("Skills", systemImage: "wand.and.stars").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
            if list.isEmpty {
                Text(model.skills.isEmpty ? "Skills show up after your first message." : "No skill matches “\(query)”.")
                    .font(.footnote).foregroundStyle(.secondary).padding(14)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(list) { s in
                        Button { pick(s.name) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: s.scope == "builtin" ? "sparkles" : "person.crop.square")
                                    .font(.system(size: 16, weight: .regular)).foregroundStyle(.secondary)
                                    .frame(width: 32, height: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("/\(s.name)").font(.subheadline.weight(.semibold).monospaced()).foregroundStyle(.primary)
                                    Text(s.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 260)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
    }
}
