import SwiftUI
import RocketCore

/// Which AI does the work, and how hard it thinks. Your few models come first; "All models" has the rest.
/// The rules for the short list are in `ModelShortlist`:
/// - Tap one of yours: it becomes the pick. The order never changes by itself.
/// - Tap a model in All models: it becomes the pick and takes the old pick's place.
/// - Hold a model in All models to carry it back and choose the place it gets.
struct ModelSheet: View {
    /// The app this is for, so its thinking level is remembered with it.
    var slug: String?
    /// A page in Settings (with the AI services under it) instead of a sheet of its own.
    var inSettings = false
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var showingAll = LaunchOptions.screen == "workspace-models"
    @State private var search = ""
    /// The short list as you arranged it (nil until the first time there are models to show).
    @State private var saved: [String]? = UserDefaults.standard.stringArray(forKey: Self.key)
    @State private var carried: String?
    @State private var suppressTap = false

    private static let key = "rocket.shortlist.v2"
    /// The older pinned list, read once so the list looks the same after an update.
    private static let legacyKey = "rocket.shortlist.v1"

    var body: some View {
        let current = model.settings.builderModel.map(Thinking.base)
        let short = rows(current)
        let page = RKForm {
            if allModels.isEmpty { nothingYet }
            else if showingAll { everything(current: current, short: short) }
            else { mine(current: current, short: short) }
            if inSettings, !showingAll { services }
        }
        .pageHeader(showingAll ? "All models" : "AI model", leading: showingAll || inSettings ? .back : .close, leave: showingAll ? { turn(false) } : nil)
        Group {
            if inSettings { page } else { page.tkSheet().modifier(SheetSize(tall: showingAll)) }
        }
        .onAppear(perform: freeze)
        .task {
            if model.buildComputer.models.isEmpty, !model.demo { await model.buildComputer.loadModels(model) }
            await model.loadFly(quietly: true)
        }
        .onChange(of: model.buildComputer.models.count) { _, _ in freeze() }
    }

    // MARK: Your models

    @ViewBuilder private func mine(current: String?, short: [String]) -> some View {
        let byId = Dictionary(allModels.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if let carried {
            HStack {
                Text("Tap a place for \(ModelName.pretty(carried))").tkFont(15).foregroundStyle(Color.soft)
                Spacer(minLength: 8)
                Button("Cancel") { withAnimation(.snappy) { self.carried = nil } }
                    .buttonStyle(PillButtonStyle()).accessibilityIdentifier("cancelCarry")
            }
            .padding(.leading, 8)
        }
        RKGroup {
            ForEach(Array(short.enumerated()), id: \.element) { i, id in
                if let m = byId[id] {
                    if i > 0 { RKDivider() }
                    Button {
                        if let c = carried { drop(c, at: i, current: current, rows: short) } else { save(short); pick(id) }
                    } label: { row(m, current: current, placing: carried != nil) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(id == current ? .isSelected : [])
                }
            }
            if let c = carried, ModelShortlist.canAppend(c, to: short) {
                RKDivider()
                Button { save(ModelShortlist.append(c, to: short)); withAnimation(.snappy) { carried = nil } } label: {
                    RKRow(icon: "plus", title: "Put it at the end", accessory: .plain)
                }
                .buttonStyle(.plain).accessibilityIdentifier("dropAtEnd")
            }
            RKDivider()
            Button { turn(true) } label: { RKRow(icon: "grid", title: "All models", value: "\(allModels.count)") }
                .buttonStyle(.plain).accessibilityIdentifier("allModels")
        }
        thinking
    }

    /// How hard it thinks, only with the levels this model really has.
    @ViewBuilder private var thinking: some View {
        let levels = model.settings.builderModel.map {
            Thinking.choices(for: $0, catalog: model.buildComputer.models.map(\.id), listed: model.buildComputer.models.effortTable)
        } ?? []
        if levels.count > 1 {
            VStack(alignment: .leading, spacing: 10) {
                TKCaps("How hard it thinks")
                RKSegments(options: levels.map { ($0.label, $0.label) },
                           selection: Binding(get: { model.thinking(slug)?.label ?? levels[0].label }, set: { model.setThinking($0, for: slug) }))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("thinkingPicker")
                RKFootnote("More thinking takes longer and costs more.")
            }
        }
    }

    /// Where the models come from: your key, and any other AI company you've connected.
    private var services: some View {
        let more = model.flyCatalog?.yourAIProviders.count ?? 0
        let ended = model.keyBalance?.warning() != nil
        let missing = !model.demo && !Keychain.has(.oneproviderKey)
        return RKGroup {
            NavigationLink(value: SettingsRoute.aiProviders) {
                RKRow(icon: "key", title: "AI services", value: missing ? "Needs a key" : ended ? "Needs you" : more > 0 ? "OneProvider and \(more) more" : "OneProvider", valueColor: missing || ended ? .need : nil)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("aiProvidersRow")
        }
    }

    // MARK: All models

    @ViewBuilder private func everything(current: String?, short: [String]) -> some View {
        let shown = allModels.filter { search.isEmpty || ModelName.pretty($0.id).localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
        RKSearch(prompt: "Search models", text: $search)
        if shown.isEmpty {
            Text("No model called “\(search)”.").tkFont(16).foregroundStyle(Color.soft).frame(maxWidth: .infinity).padding(.vertical, 30)
        }
        ForEach(ModelName.grouped(shown)) { section in
            VStack(alignment: .leading, spacing: 9) {
                TKCaps(section.maker)
                RKGroup {
                    ForEach(Array(section.models.enumerated()), id: \.element.id) { i, m in
                        if i > 0 { RKDivider() }
                        row(m, current: current)
                            .onTapGesture {
                                if suppressTap { suppressTap = false; return }
                                save(ModelShortlist.picked(m.id, previous: current, in: short))
                                pick(m.id)
                                turn(false)
                            }
                            .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                                suppressTap = true
                                carried = m.id
                                turn(false)
                            })
                            .accessibilityAddTraits(m.id == current ? [.isButton, .isSelected] : .isButton)
                    }
                }
            }
        }
        RKFootnote("Hold a model to choose its place in your short list.")
    }

    private func row(_ m: ProviderModel, current: String?, placing: Bool = false) -> some View {
        HStack(spacing: 14) {
            ProviderLogo(maker: ModelName.maker(m.id, ownedBy: m.ownedBy), size: 20).foregroundStyle(Color.soft).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(ModelName.pretty(m.id)).tkFont(17).foregroundStyle(Color.ink)
                Text(about(m)).tkFont(14.5).foregroundStyle(Color.soft)
            }
            Spacer(minLength: 8)
            if placing { Image(ic: "point").icon(18).foregroundStyle(Color.faint) }
            else if m.id == current { Image(ic: "check").icon(20).foregroundStyle(Color.ink) }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// One plain line about a model: what it's like when that's known, otherwise who makes it and what it costs.
    private func about(_ m: ProviderModel) -> String {
        let made = ModelName.maker(m.id, ownedBy: m.ownedBy)
        let via = model.flyProviderName(m.id).map { $0 == made ? "\(made) direct" : "\(made) through \($0)" }
        let id = m.id.lowercased()
        if via == nil, id.contains("claude") {
            if id.contains("opus") { return "Best at hard things. Costs most." }
            if id.contains("sonnet") { return "Good at nearly everything." }
            if id.contains("haiku") { return "Quick and cheap." }
        }
        guard let p = m.price else { return via ?? made }
        let per = p.input + p.output * 0.25
        return (via ?? made) + " · " + (per < 1 ? "low cost" : per < 6 ? "medium cost" : "high cost")
    }

    /// Before there are models: loading, what went wrong, or that the key is missing.
    @ViewBuilder private var nothingYet: some View {
        if let why = model.buildComputer.modelsProblem {
            EmptyStateCard(icon: "model", title: "No models right now", text: why) {
                Button("Try again") { Task { await model.buildComputer.loadModels(model) } }.buttonStyle(CompactCapsuleStyle())
            }
        } else if Keychain.has(.oneproviderKey) || model.demo {
            ProgressView().frame(maxWidth: .infinity, minHeight: 220)
        } else {
            EmptyStateCard(icon: "key", title: "No AI key yet", text: "Add your AI key in Settings to see the models.")
        }
    }

    // MARK: Rules

    /// Every model that can be picked, in the AI service's order.
    private var allModels: [ProviderModel] {
        let listed = Set(Thinking.listed(model.buildComputer.models.map(\.id)))
        return model.buildComputer.models.filter { $0.supportsTools != false && listed.contains($0.id) }
    }

    private func rows(_ current: String?) -> [String] {
        let makers = Dictionary(allModels.map { ($0.id, ModelName.maker($0.id, ownedBy: $0.ownedBy)) }, uniquingKeysWith: { a, _ in a })
        return ModelShortlist.rows(saved: saved, legacyPinned: UserDefaults.standard.stringArray(forKey: Self.legacyKey) ?? [],
                                   current: current, available: allModels.map(\.id), maker: { makers[$0] ?? ModelName.maker($0) })
    }

    /// The first time there are models, the list is saved as it looks, so it never shifts by itself.
    private func freeze() {
        guard saved == nil, !allModels.isEmpty else { return }
        save(rows(model.settings.builderModel.map(Thinking.base)))
    }

    private func save(_ r: [String]) {
        saved = r
        UserDefaults.standard.set(r, forKey: Self.key)
    }

    /// Put the held model in a place: the one there makes room (or the two swap if it was already listed).
    private func drop(_ id: String, at index: Int, current: String?, rows: [String]) {
        let r = ModelShortlist.drop(id, at: index, in: rows, current: current)
        save(r.rows)
        if let p = r.pick { pick(p) }
        withAnimation(.snappy) { carried = nil }
    }

    private func pick(_ id: String) {
        Task { await model.updateSettings("rocket: builder model") { $0.builderModel = Thinking.base(id) } }
    }

    private func turn(_ all: Bool) {
        withAnimation(calm ? nil : .snappy) { showingAll = all }
        if !all { search = "" }
    }
}

/// As tall as the short list needs, or the whole screen for all models.
private struct SheetSize: ViewModifier {
    var tall: Bool
    @State private var height: CGFloat = 480
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { ($0.contentSize.height + $0.contentInsets.top).rounded(.up) } action: { _, h in
                if !tall, h > 120 { height = h }
            }
            .presentationDetents(tall ? [.large] : [.height(height)])
    }
}
