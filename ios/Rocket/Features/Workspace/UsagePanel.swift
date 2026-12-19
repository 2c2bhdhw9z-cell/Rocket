import SwiftUI
import RocketCore

/// The meter left of Send: Plan Mode, fuel left, and the context window (tap through for detail).
struct UsagePopover: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @State private var path: [String] = LaunchOptions.screen == "workspace-context-detail" ? ["context"] : []

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showingDetail: Bool { !path.isEmpty }

    @State private var menuHeight: CGFloat = 0
    @State private var detailHeight: CGFloat = 0
    private let width: CGFloat = 320
    private let maxHeight: CGFloat = 560

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let fraction = model.contextFraction(slug)
        // The menu and the Context Window page slide as one strip, clipped to the popover. The popover is exactly as
        // tall as the page showing (measured), so there is no empty space under either page.
        let shown = showingDetail ? detailHeight : menuHeight
        HStack(alignment: .top, spacing: 0) {
            page(menu(t, fraction: fraction), height: $menuHeight)
            page(detail, height: $detailHeight)
        }
        .offset(x: showingDetail ? -width : 0)
        .frame(width: width, height: shown > 0 ? min(shown, maxHeight) : nil, alignment: .topLeading)
        .clipped()
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.32), value: showingDetail)
        .background(t.sheet)
        .presentationBackground(t.sheet)
        .task { await model.loadKeyBalance() }
    }

    /// One page of the strip: its natural height is measured; a page taller than the popover's cap scrolls.
    private func page<Content: View>(_ content: Content, height: Binding<CGFloat>) -> some View {
        ScrollView {
            content
                .frame(width: width)
                .background(GeometryReader { g in Color.clear.preference(key: PageHeightKey.self, value: g.size.height) })
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(width: width)
        .onPreferenceChange(PageHeightKey.self) { height.wrappedValue = $0 }
    }

    private func menu(_ t: TK, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(get: { model.planMode[slug] == true }, set: { model.setPlanMode($0, for: slug) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plan Mode").tkFont(15, weight: .semibold).foregroundStyle(t.text)
                    Text("Plan first; nothing changes until you tap Implement.").tkFont(12).foregroundStyle(t.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // The app tint is white in dark mode, which made the switch white on white when on.
            .tint(TK.done)
            .accessibilityIdentifier("planModeToggle")
            Divider()
            FuelGauge(fuel: model.prepaidFuel)
            // A new app on Home has no chat yet, so no context window to show.
            if slug != AppModel.newAppKey {
            Divider()
            Button { path = ["context"] } label: {
                HStack {
                    Text("Context window").tkFont(15).foregroundStyle(t.text)
                    Spacer()
                    Text("\(model.contextPercent(slug))%").tkFont(15).foregroundStyle(fraction >= ChatContext.warnAt ? Color.orange : t.secondary).monospacedDigit()
                    Image(systemName: "chevron.right").tkFont(12, weight: .semibold).foregroundStyle(t.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("contextWindowRow")
            }
        }
        .padding(18)
    }

    private var detail: some View {
        VStack(spacing: 0) {
            HStack {
                Button { path = [] } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.primary)
                        .frame(width: 34, height: 34).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rocketGlass(Circle())
                .accessibilityLabel("Back")
                Spacer()
                Text("Context Window").tkFont(16, weight: .semibold)
                Spacer()
                Color.clear.frame(width: 34, height: 34)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
            ContextDetail(slug: slug)
        }
    }
}

private struct PageHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Context Window, kept small: a little ring, tokens used of the window, when it compacts, what takes the room, Compact Now.
struct ContextDetail: View {
    let slug: String
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance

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
        return [ContextPart(id: "System", tokens: sum(["instructions", "rules", "notes", "remember", "database"])),
                ContextPart(id: "Messages", tokens: sum(["messages"])),
                ContextPart(id: "Files", tokens: sum(["canvas"])),
                ContextPart(id: "Tools", tokens: sum(["tools", "skills"]))].filter { $0.tokens > 0 }
    }

    var body: some View {
        let used = model.contextUsed(slug)
        let window = model.contextWindow
        let fraction = ChatContext.fraction(used: used.tokens, window: window)
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    ContextRing(fraction: fraction, size: 46, lineWidth: 5)
                    Text("\(model.contextPercent(slug))%").tkFont(12, weight: .semibold).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(model.contextPercent(slug)) percent of the context window used")
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ChatContext.short(used.tokens)) / \(ChatContext.short(window)) tokens").tkFont(14, weight: .semibold).monospacedDigit()
                    Text("Compacts on its own at \(ChatContext.short(Int(Double(window) * ChatContext.autoCompactAt)))").tkFont(11).foregroundStyle(.secondary)
                    Text(used.measured ? "Counted by \(model.settings.builderModel.flatMap(model.flyProviderName) ?? "OneProvider") on the last reply." : "Estimated until the first reply comes back.").tkFont(10).foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }
            Text("Everything the AI reads with each message: the instructions, your rules and notes, this chat, and the work done in it so far (files it read, commands it ran and their output). When it fills, the older part gets summed up so the chat can go on.")
                .tkFont(11).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !groups.isEmpty {
                let total = max(1, groups.reduce(0) { $0 + $1.tokens })
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(groups) { g in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(g.id).tkFont(12)
                                Spacer()
                                Text(ChatContext.short(g.tokens)).tkFont(11).foregroundStyle(.secondary).monospacedDigit()
                            }
                            FuelBar(fraction: Double(g.tokens) / Double(total), tint: appearance.accentColor, height: 3)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Button { Task { await model.compactChat(slug) } } label: { Text("Compact Now").frame(maxWidth: .infinity) }
                .buttonStyle(AccentPillStyle(height: 38))
                .disabled(!model.canCompact(slug))
                .accessibilityIdentifier("compactButton")
            if !model.canCompact(slug) {
                Text("Compact needs more than \(ChatContext.keepRecent) messages.").tkFont(10).foregroundStyle(.tertiary)
            }
            Button("Continue in a new chat") { Task { await model.continueInNewChat(slug) } }
                .tkFont(13, weight: .semibold).foregroundStyle(appearance.accentText)
                .frame(minHeight: 32)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}
