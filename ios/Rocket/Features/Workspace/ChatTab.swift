import SwiftUI
import RocketCore

/// The chat with Rocket about one app.
struct ChatTab: View {
    let project: Project
    @Binding var openMilestoneId: String?
    var show: (WorkspaceTab) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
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

    private var slug: String { project.slug }
    private var idle: Bool { model.buildComputer.runningJob[slug] == nil }

    /// Changes as the running job's steps come in (a new step, or about two more lines of thinking).
    private var liveTick: Int {
        let evs = model.buildComputer.events[slug] ?? []
        return evs.count * 1000 + (evs.last?.text.count ?? 0) / 120
    }

    var body: some View {
        ScrollViewReader { proxy in
            messages
                // Opens at the latest message; a short chat sits just above the message box.
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(nil, for: .sizeChanges)
                .defaultScrollAnchor(.bottom, for: .alignment)
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onScrollPhaseChange { _, phase in userScrolling = phase == .interacting || phase == .decelerating || phase == .tracking }
                .onScrollGeometryChange(for: CGFloat.self) { g in
                    // The visible part leaves out what the bars cover, so this is 0 with the last message just above the message box.
                    max(0, g.contentSize.height - g.visibleRect.maxY)
                } action: { _, distance in
                    // Hysteresis: the arrow shows only when clearly scrolled up, and hides only when back near the bottom.
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) {
                        if distance > 260 { if !showScrollDown { showScrollDown = true } }
                        else if distance < 60 { if showScrollDown { showScrollDown = false } }
                        nearBottom = distance < 120
                    }
                }
                .onChange(of: liveTick) { _, _ in
                    // The live steps grow (thinking streams in): stay with them if the owner is at the bottom.
                    guard nearBottom, !userScrolling else { return }
                    proxy.scrollTo("chatBottom", anchor: .bottom)
                }
                .onChange(of: model.visibleThread(slug).count) { old, new in
                    // A new message scrolls into view only if the owner was already at the bottom and isn't scrolling.
                    guard new > old, nearBottom, !userScrolling else { return }
                    withAnimation(.smooth) { proxy.scrollTo("chatBottom", anchor: .bottom) }
                }
                .overlay(alignment: .bottom) {
                    // Animated on its own: an animation on the whole ScrollView also moved the messages.
                    Group { if showScrollDown {
                        GlassCircle(ic: "arrowdown", label: "Scroll to the latest message") { withAnimation(.snappy) { proxy.scrollTo("chatBottom", anchor: .bottom) } }
                            .padding(.bottom, 12)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    } }
                    .animation(.snappy, value: showScrollDown)
                }
                .launchBody()
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { dock.environment(\.colorScheme, scheme) }
        .alert("Rocket is still working", isPresented: $choosingSend) {
            Button("Tell it now") { send { text, _, _ in await model.steer(slug, text: text) } }
            Button("Send when it's done") { send { text, photos, files in model.queueChat(slug, text: text, images: photos, files: files) } }
            Button("Stop it and send", role: .destructive) { send { text, photos, files in await model.stopAndSend(slug, text: text, images: photos, files: files) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Telling it now reaches it after the step it's on, without stopping it.")
        }
        .alert("Go back to this point?", isPresented: Binding(get: { goBackTo != nil }, set: { if !$0 { goBackTo = nil } })) {
            Button("Go back") { if let m = goBackTo { Task { await model.goBack(slug, to: m) } }; goBackTo = nil }
            Button("Cancel", role: .cancel) { goBackTo = nil }
        } message: {
            Text("The app goes back to how it was after this reply. Nothing is lost: later work stays in History and you can go forward again.")
        }
        .overlay { if model.busy { ProgressView().padding(20).rocketGlass(RoundedRectangle(cornerRadius: 20, style: .continuous), interactive: false) } }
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
            await model.loadThread(slug)
            await model.loadSkills(slug)
            await model.loadContextParts(slug)
        }
    }

    // MARK: Messages

    private var messages: some View {
        ScrollView {
            // A plain VStack: LazyVStack estimates off-screen row heights and corrects them as rows
            // appear, which made the messages jump up and down.
            VStack(alignment: .leading, spacing: 6) {
                let msgs = model.visibleThread(slug)
                let lastReply = msgs.last(where: { $0.role == .assistant })?.id
                let lastVersion = msgs.last(where: { $0.commitSha != nil && !model.notVersions.contains($0.id) })?.id
                if model.chats(slug).count > 1, let title = model.currentChat(slug)?.title {
                    Text(title).tkFont(14.5).foregroundStyle(Color.faint).frame(maxWidth: .infinity).padding(.bottom, 6)
                }
                if msgs.isEmpty, idle {
                    Text("Say what you want, and Rocket plans and builds it here.")
                        .tkFont(17).foregroundStyle(Color.soft).multilineTextAlignment(.center)
                        .padding(.horizontal, 40).padding(.bottom, 24)
                        .frame(maxWidth: .infinity)
                }
                ForEach(msgs) { m in
                    MessageRow(message: m, slug: slug, canGoBack: model.currentChat(slug)?.isFork != true,
                               fork: { Task { await model.forkChat(slug, from: m) } },
                               goBack: { goBackTo = m },
                               edit: editAction(m),
                               regenerate: m.id == lastReply ? regenerateAction(m) : nil,
                               implement: m.id == lastReply ? implementAction(m) : nil,
                               seeIt: m.id == lastVersion ? { show(.preview) } : nil)
                        .id(m.id)
                }
                if !idle { WorkingCard(slug: slug) }
                if !model.buildComputer.isReady { BuildComputerCard().padding(.top, 14) }
                Color.clear.frame(height: 1).id("chatBottom")
            }
            .frame(maxWidth: 700).frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 14)
        }
    }

    // MARK: Above and in the message box

    @ViewBuilder private var dock: some View {
        VStack(spacing: 8) {
            if draft.hasPrefix("/") {
                SkillPicker(query: String(draft.dropFirst())) { picked in skill = picked; draft = "" }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            notes
            if model.signInEnded {
                SignInEndedCard()
            } else {
                Composer(draft: $draft, attachments: $attachments, placeholder: model.planMode[slug] == true ? "Plan a change" : "Ask for a change",
                         canSend: !draft.hasPrefix("/"), slug: slug,
                         stop: idle ? nil : { Task { await model.stopChat(slug: slug) } }, send: submit)
            }
        }
        .padding(.horizontal, 14).padding(.top, 6)
        .animation(.smooth(duration: 0.25), value: draft.hasPrefix("/"))
        .launchBar(from: .bottom)
    }

    /// What matters for the next message, each as one quiet line.
    @ViewBuilder private var notes: some View {
        let milestone = model.roadmap(for: slug).milestones.first { $0.id == openMilestoneId }
        VStack(spacing: 2) {
            if let w = model.quietWarning, !model.signInEnded, idle {
                DockNote(ic: "fuel", text: w, color: .need, action: "Fuel", run: { model.fuelOpen = true })
            }
            if fraction >= ChatContext.warnAt, !warnDismissed.contains(model.chatKey(slug)) {
                DockNote(ic: "thought", text: "This chat is \(Int((fraction * 100).rounded()))% full", color: .need,
                         action: model.canCompact(slug) ? "Sum it up" : nil, run: { Task { await model.compactChat(slug) } },
                         hide: { warnDismissed.insert(model.chatKey(slug)) })
                    .accessibilityIdentifier("contextWarning")
            }
            if model.liveStopped[slug] != nil { LiveStoppedNote(slug: slug) }
            if model.limitPaused[slug] != nil {
                DockNote(ic: "pause", text: "Paused at the spending limit for this run", color: .need, action: "Carry on", run: { Task { await model.carryOnAfterLimit(slug) } })
                    .accessibilityIdentifier("carryOn")
            }
            ForEach(model.queuedChats[slug] ?? []) { q in
                DockNote(ic: "clock", text: "Next: \(CanvasNote.parse(q.text).map { "\($0.name). \($0.words)" } ?? (q.text.isEmpty ? "files" : q.text))", hideLabel: "Don't send this", hide: { model.unqueue(slug, q.id) })
            }
            if let milestone { DockNote(ic: "plan", text: "About: \(milestone.title)", hideLabel: "Not about this step", hide: { openMilestoneId = nil }) }
            if let skill { DockNote(ic: "skill", text: "Using \(skill)", hideLabel: "Stop using \(skill)", hide: { self.skill = nil }) }
            if editing != nil { DockNote(ic: "pencil", text: "Editing your message", hideLabel: "Stop editing", hide: { editing = nil; draft = "" }) }
        }
    }

    private func submit() {
        let text = draft
        // While it's working: tell it now, send this later, or stop and send.
        if !idle, editing == nil { choosingSend = true; return }
        if let edited = editing {
            editing = nil; draft = ""
            Task { await model.editAndResend(slug, message: edited, text: text) }
            return
        }
        let use = skill, photos = attachments.photos, files = attachments.files
        draft = ""; skill = nil; attachments = []
        nearBottom = true
        Task { await model.sendChat(text, slug: slug, milestoneId: openMilestoneId, skill: use, images: photos, files: files) }
    }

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
        guard idle, model.isPlan(m) else { return nil }
        return { Task { await model.implementPlan(project.slug) } }
    }

    /// How much of the model's memory this chat uses (the AI service's own count when there is one).
    private var fraction: Double { model.contextFraction(slug) }
}

/// One quiet line above the message box, with at most one thing to tap.
struct DockNote: View {
    var ic: String
    var text: String
    var color: Color = .soft
    var action: String? = nil
    var run: (() -> Void)? = nil
    var hideLabel = "Hide"
    var hide: (() -> Void)? = nil

    init(ic: String, text: String, color: Color = .soft, action: String? = nil, hideLabel: String = "Hide", run: (() -> Void)? = nil, hide: (() -> Void)? = nil) {
        self.ic = ic; self.text = text; self.color = color; self.action = action; self.run = run; self.hideLabel = hideLabel; self.hide = hide
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(ic: ic).icon(18).foregroundStyle(color)
            Text(text).tkFont(14.5).foregroundStyle(Color.soft).lineLimit(3)
            Spacer(minLength: 4)
            if let action, let run {
                Button(action, action: run).tkFont(14.5, weight: .semibold).foregroundStyle(Color.ink).frame(minHeight: 40)
            }
            if let hide {
                Button(action: hide) { Image(ic: "close").icon(16).foregroundStyle(Color.faint).frame(width: 36, height: 36).contentShape(Rectangle()) }
                    .accessibilityLabel(hideLabel)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 12).padding(.trailing, hide == nil ? 12 : 4)
        .frame(minHeight: 36)
        .accessibilityElement(children: .contain)
    }
}

/// The Lock Screen card stopped showing progress; the build carries on. Stopping always needs a deliberate tap.
struct LiveStoppedNote: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @State private var confirmStop = false

    var body: some View {
        DockNote(ic: "lock", text: "The Lock Screen card stopped. The build is still going.", action: "Stop it", run: { confirmStop = true },
                 hide: { model.liveStopped[slug] = nil })
            .accessibilityIdentifier("keepGoing")
            .alert("Stop this build?", isPresented: $confirmStop) {
                Button("Stop build", role: .destructive) { Task { await model.stopLiveBuild(slug) } }
                Button("Keep going", role: .cancel) {}
            } message: { Text("What's done so far stays saved.") }
    }
}

// MARK: A message

/// A fenced code block in a reply: monospaced, scrolls sideways, its own Copy button.
struct CodeBlock: View {
    var language: String
    var code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "Code" : language).tkFont(14).foregroundStyle(Color.soft)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", ic: copied ? "check" : "copy").tkFont(14, weight: .medium)
                }
                .buttonStyle(.plain).foregroundStyle(Color.soft)
                .frame(minHeight: 36)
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
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.ink.opacity(0.07)))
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
    /// Plan first reply: build the plan.
    var implement: (() -> Void)? = nil
    /// The latest saved version: open the app itself.
    var seeIt: (() -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var showSummary = false
    @State private var showSteps = false

    private static let bubble = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        switch message.role {
        case .system: notice
        case .summary: summary
        case .owner: mine
        default: reply
        }
    }

    // MARK: Yours

    private var mine: some View {
        let steering = message.text.hasPrefix("Steering: ")
        // The photos that went with it, when this phone still has them; the chat's own record only counts them.
        let photos = message.text.contains("\n📎 ") ? SentPhotos.of(message.id) : []
        let text = photos.isEmpty ? message.text : message.text.replacingOccurrences(of: "\n📎 \\d+ photos?(?=\n|$)", with: "", options: .regularExpression)
        let about = CanvasNote.parse(text)
        let words = about?.words ?? (steering ? String(text.dropFirst("Steering: ".count)) : text)
        return VStack(alignment: .trailing, spacing: 6) {
            if !photos.isEmpty { sent(photos, about?.name) }
            else if let about { Label("About “\(about.name)”", ic: "canvas").tkFont(14).foregroundStyle(Color.faint).padding(.trailing, 12) }
            if !words.isEmpty, photos.isEmpty || words.range(of: "^\\(\\d* ?photos?\\)$", options: .regularExpression) == nil {
                Text(words)
                    .tkFont(17).lineSpacing(2).foregroundStyle(Color.ink)
                    .padding(.horizontal, 16).padding(.vertical, 13)
                    .background(Self.bubble.fill(appearance.bubble))
                    .contentShape(.contextMenuPreview, Self.bubble)
                    .contextMenu { menu }
            }
            if steering { Text("Told it while it worked").tkFont(13).foregroundStyle(Color.faint).padding(.trailing, 12) }
        }
        .padding(.leading, 60)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 22)
    }

    /// One photo in its own shape; several side by side.
    private func sent(_ photos: [UIImage], _ name: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: photos.count == 1 ? 22 : 16, style: .continuous)
        return HStack(spacing: 6) {
            ForEach(Array(photos.prefix(3).enumerated()), id: \.offset) { _, p in
                let fits = min(260 / max(1, p.size.width), 270 / max(1, p.size.height))
                let size = photos.count == 1 ? CGSize(width: p.size.width * fits, height: p.size.height * fits) : CGSize(width: 84, height: 112)
                Image(uiImage: p).resizable().scaledToFill().frame(width: size.width, height: size.height)
                    .clipShape(shape).overlay(shape.strokeBorder(Color.ink.opacity(0.14), lineWidth: 0.5))
            }
            if photos.count > 3 { Text("+\(photos.count - 3)").tkFont(15, weight: .medium).foregroundStyle(Color.soft) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name.map { "“\($0)” from the Canvas, as you sent it" } ?? "\(photos.count) photo\(photos.count == 1 ? "" : "s")")
        .accessibilityIdentifier("sentPhotos")
    }

    // MARK: Rocket's

    private var reply: some View {
        let steps = message.steps ?? []
        let opens = steps.contains { !StepLines.isBlank($0) }
        let failed = model.failedReplies.contains(message.id)
        let plan = model.isPlan(message)
        let finished = model.finishedReplies.contains(message.id)
        return VStack(alignment: .leading, spacing: 6) {
            if failed || plan || finished || opens || (message.workedMs ?? 0) >= 1000 {
                Button { withAnimation(.smooth(duration: 0.25)) { showSteps.toggle() } } label: {
                    StatusLine(ic: plan || finished ? "plan" : "chat", title: finished ? "Every step" : plan ? "Plan" : worked,
                               word: failed ? "Didn’t work" : plan ? "Ready" : "Done", pulse: failed ? .failed : .done, open: opens ? showSteps : nil)
                        .frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).allowsHitTesting(opens)
                .accessibilityHint(!opens ? "" : showSteps ? "Hides what it did" : "Shows what it did")
                .padding(.leading, 12).padding(.trailing, 6).padding(.top, 18)
                if showSteps, opens {
                    StepBox(items: StepLines.shown(steps).enumerated().map { StepRows.Item(id: "\($0.offset)", step: $0.element) }, maxHeight: 440).transition(.opacity)
                }
            } else {
                Color.clear.frame(height: 8)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(MessageSegment.split(shownText).enumerated()), id: \.offset) { _, seg in
                    switch seg {
                    case .text(let s): Text(Self.rich(s)).tkFont(17).lineSpacing(3).foregroundStyle(Color.ink).tint(appearance.highlight)
                    case .code(let lang, let code): CodeBlock(language: lang, code: code)
                    }
                }
                // Files the AI sent (an .ipa, a zip…): download right here.
                ForEach(message.files ?? []) { FileCard(file: $0) }
                // What it put on the Canvas, only when it's really there.
                ForEach(placed) { CanvasCard(slug: slug, item: $0, place: "\(message.id)-\($0.id)") }
                actions(failed: failed, finished: finished)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(Self.bubble.fill(Color.card))
            .contentShape(.contextMenuPreview, Self.bubble)
            .contextMenu { menu }
            .padding(.trailing, 28)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The last few things this reply put on the Canvas.
    private var placed: [CanvasItem] {
        guard let canvas = model.canvases[slug] else { return [] }
        var out: [CanvasItem] = []
        for step in message.steps ?? [] {
            if let item = canvas.added(by: step), !out.contains(where: { $0.id == item.id }) { out.append(item) }
        }
        return out.suffix(3)
    }

    /// At most a couple of soft pills under the words: see it, build the plan, try again.
    @ViewBuilder private func actions(failed: Bool, finished: Bool) -> some View {
        let undo = failed && (model.threads[model.chatKey(slug)] ?? []).contains { $0.commitSha != nil }
        if let implement {
            Button("Build this plan", action: implement).buttonStyle(CompactCapsuleStyle(height: 44)).accessibilityIdentifier("implementPlan")
        }
        if failed, let regenerate {
            pill("reload", "Try again", regenerate).accessibilityIdentifier("retryReply")
        }
        if undo { pill("history", "Go back to last working") { Task { await model.goBackToLastWorking(slug) } } }
        if finished { pill("model", "More ideas") { Task { await model.moreIdeas(slug) } }.accessibilityIdentifier("moreIdeas") }
        if let seeIt { pill("preview", "See it", seeIt).accessibilityIdentifier("openPreview") }
    }

    private func pill(_ ic: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) { Image(ic: ic).icon(20); Text(title).tkFont(15, weight: .medium) }
                .foregroundStyle(Color.ink)
                .padding(.leading, 10).padding(.trailing, 14).frame(minHeight: 40)
                .background(Capsule().fill(Color.raised)).contentShape(Capsule())
        }
        .buttonStyle(Press())
    }

    private var worked: String { message.workedMs.map { "Worked \(StepLines.duration(Int(($0 + 500) / 1000)))" } ?? "Steps" }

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
        Button { UIPasteboard.general.string = message.text } label: { Label("Copy", ic: "copy") }
        ShareLink(item: message.text) { Label("Share", ic: "share") }
        if message.role == .owner, let edit { Button(action: edit) { Label("Edit", ic: "pencil") } }
        if message.role == .assistant, let regenerate { Button(action: regenerate) { Label("Regenerate", ic: "reload") } }
        if let fork, !model.demo { Button(action: fork) { Label("Fork from here", ic: "branch") } }
        if message.commitSha != nil, canGoBack, let goBack, !model.demo {
            Button(action: goBack) { Label("Go back to this point", ic: "history") }
        }
    }

    /// "Continued in …" / "Forked from …": tap to open the linked chat.
    private var notice: some View {
        let chat = model.currentChat(slug)
        let target = message.text.hasPrefix("Continued in") ? chat?.continuedIn : message.text.hasPrefix("Forked from") ? chat?.forkedFrom : nil
        return Button { if let target { Task { await model.openChat(slug, target) } } } label: {
            HStack(spacing: 7) {
                Image(ic: message.text.hasPrefix("Forked") ? "branch" : message.text.hasPrefix("Went back") ? "history" : "next").icon(17)
                Text(message.text).multilineTextAlignment(.center)
                if target != nil { Image(ic: "go").icon(13) }
            }
            .tkFont(14.5).foregroundStyle(Color.soft)
            .frame(maxWidth: .infinity).padding(.top, 18).padding(.bottom, 4)
        }
        .buttonStyle(.plain).allowsHitTesting(target != nil)
    }

    /// The carried-over summary at the top of a continued chat.
    private var summary: some View {
        let parts = message.text.components(separatedBy: "\n\n")
        let head = parts.first ?? ""
        let body = parts.dropFirst().joined(separator: "\n\n")
        let from = message.id.hasPrefix("compact-") ? nil : model.currentChat(slug)?.continuedFrom
        return VStack(alignment: .leading, spacing: 8) {
            Button { if let from { Task { await model.openChat(slug, from) } } } label: {
                HStack(spacing: 7) {
                    Image(ic: message.id.hasPrefix("compact-") ? "compact" : "back").icon(17)
                    Text(head).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .tkFont(14.5).foregroundStyle(Color.soft)
            }
            .buttonStyle(.plain).allowsHitTesting(from != nil)
            if !body.isEmpty {
                Text(body).tkFont(15).foregroundStyle(Color.ink.opacity(0.85)).lineLimit(showSummary ? nil : 3)
                Button(showSummary ? "Show less" : "Read it all") { withAnimation(.snappy) { showSummary.toggle() } }
                    .buttonStyle(.plain).tkFont(15, weight: .medium).foregroundStyle(Color.ink).frame(minHeight: 32)
            }
        }
        .padding(16)
        .overlay(Self.bubble.strokeBorder(Color.line, lineWidth: 1))
        .padding(.top, 10)
    }
}

// MARK: Working on it

/// Live progress of one change: a status line with the time, then the AI's steps as they happen (its thinking word by
/// word, what it did) in a box that keeps the newest line in view. A question it's stuck on shows as a card.
struct WorkingCard: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @State private var folded = false
    /// What was asked and answered during this run.
    @State private var answers: [(id: UUID, question: String, answer: String)] = []

    var body: some View {
        let bc = model.buildComputer
        let job = bc.runningJob[slug]
        let evs = (bc.events[slug] ?? []).filter { $0.jobId == job }
        let items = Self.items(evs)
        let asks = model.openQuestions(slug).suffix(2)
        // A phone step (reading a web page, the calendar) says what it's waiting on.
        let now = evs.last.flatMap { $0.type == "phone_request" ? $0.text : nil }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(answers, id: \.id) { a in
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.question).foregroundStyle(Color.ink)
                    Text("You chose \(a.answer)").foregroundStyle(Color.soft)
                }
                .tkFont(15).padding(.horizontal, 16).padding(.vertical, 12)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                .padding(.top, 14)
            }
            Button { withAnimation(.smooth(duration: 0.25)) { folded.toggle() } } label: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let secs = job.flatMap { bc.jobStarted[$0] }.map { " " + StepLines.duration(Int(max(0, ctx.date.timeIntervalSince($0)))) } ?? ""
                    StatusLine(ic: "chat", title: title, word: asks.isEmpty ? model.state(of: slug).word + secs : "Needs you",
                               pulse: asks.isEmpty ? .busy : .need, open: items.isEmpty ? nil : !folded)
                }
                .frame(minHeight: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).allowsHitTesting(!items.isEmpty)
            .accessibilityHint(folded ? "Shows what it's doing" : "Hides what it's doing")
            .padding(.leading, 12).padding(.trailing, 6).padding(.top, 14)
            if !folded, !items.isEmpty { StepBox(items: items) }
            if let now, asks.isEmpty { Text(now).tkFont(15).foregroundStyle(Color.soft).padding(.leading, 12) }
            ForEach(Array(asks)) { ev in
                QuestionCard(question: ev.text, options: [("Go ahead", "Rocket carries on with it."), ("Not now", "Rocket skips it and does the rest.")]) { i in
                    withAnimation(.smooth) { answers.append((ev.id, ev.text, i == 0 ? "Go ahead" : "Not now")) }
                    Task { await bc.answer(ev, approve: i == 0) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The step being built, or simply this request.
    private var title: String {
        guard model.buildComputer.isBuilding(slug) else { return "Your request" }
        return model.roadmap(for: slug).milestones.first { $0.status == .inProgress }?.title ?? "Your app"
    }

    /// The live lines as steps: thoughts, tool steps, notes, and a build's "Step 2: …" lines.
    static func items(_ evs: [WorkerEvent]) -> [StepRows.Item] {
        evs.compactMap(item).filter { !StepLines.isBlank($0.step) }
    }

    private static func item(_ ev: WorkerEvent) -> StepRows.Item? {
        let id = ev.id.uuidString
        switch ev.type {
        case "progress":
            switch ev.kind {
            case "thought": return .init(id: id, step: ChatStep(kind: "thought", text: ev.text))
            case "tool": return .init(id: id, step: ChatStep(kind: "tool", name: ev.tool, ok: ev.ok, target: ev.target, input: ev.input, output: ev.output))
            default: return .init(id: id, step: ChatStep(kind: "note", text: ev.text))
            }
        case "step": return .init(id: id, step: ChatStep(kind: "note", text: ev.text))
        default: return nil
        }
    }
}

/// A question Rocket is waiting on, with its answers. The first one is what it would pick.
struct QuestionCard: View {
    var question: String
    var options: [(title: String, about: String)]
    var pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question).tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                Button { pick(i) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.title).tkFont(16, weight: .semibold).foregroundStyle(Color.ink)
                        if !o.about.isEmpty { Text(o.about).tkFont(14).foregroundStyle(Color.soft) }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.raised))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(Press())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.card))
    }
}

/// Shown until Rocket's computer is running. It sets itself up on the first request; progress shows here.
struct BuildComputerCard: View {
    /// In a chat it only shows while getting ready or after a problem; Settings shows it always.
    var alwaysShow = false
    @Environment(AppModel.self) private var model
    @State private var showDetails = false

    var body: some View {
        let bc = model.buildComputer
        switch bc.status {
        case .working(let step):
            VStack(alignment: .leading, spacing: 4) {
                StatusLine(ic: "computer", title: "Build computer", word: "Getting ready", pulse: .busy)
                Text(step.components(separatedBy: "\n").first ?? step).tkFont(14.5).foregroundStyle(Color.faint)
            }
            .padding(.horizontal, 12)
        case .failed(let why):
            VStack(alignment: .leading, spacing: 0) {
                Text("The build computer didn’t start").tkFont(17, weight: .semibold).foregroundStyle(Color.ink)
                Text(plain(why)).tkFont(15).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                Button("Try again") { Task { await model.retryBuildComputer() } }.buttonStyle(AccentButtonStyle()).padding(.top, 14)
                Button { withAnimation(.smooth) { showDetails.toggle() } } label: {
                    Text(showDetails ? "Hide details" : "Details").tkFont(15).foregroundStyle(Color.soft).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                if showDetails {
                    Text(bc.failureDetail ?? why).tkFont(13, design: .monospaced).foregroundStyle(Color.soft)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16).cardSurface()
        case .ready:
            if alwaysShow { RKFootnote("Ready to build.") }
        case .notSetUp:
            if alwaysShow {
                if let b = bc.blocker(for: model) { RKFootnote(b) } else {
                    RKFootnote("It gets ready by itself when you send a message.")
                    Button("Get ready now") { Task { await model.retryBuildComputer() } }.buttonStyle(SecondaryButtonStyle())
                }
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

/// Typing "/" in the message box lists the skills that are on for this app.
struct SkillPicker: View {
    var query: String
    var pick: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let q = query.lowercased()
        let list = model.skills.filter { !$0.off && (q.isEmpty || $0.name.contains(q) || $0.description.lowercased().contains(q)) }
        ScrollView {
            LazyVStack(spacing: 0) {
                if list.isEmpty {
                    Text(model.skills.isEmpty ? "Skills show up after your first message." : "No skill matches “\(query)”.")
                        .tkFont(15).foregroundStyle(Color.soft).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(list) { s in
                    Button { pick(s.name) } label: { RKRow(icon: s.scope == "builtin" ? "skill" : "person", title: s.name, subtitle: s.description, accessory: .plain) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: list.isEmpty ? 60 : min(300, CGFloat(list.count) * 76 + 8))
        .rocketGlass(RoundedRectangle(cornerRadius: 26, style: .continuous), interactive: false)
    }
}
